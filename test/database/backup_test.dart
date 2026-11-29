import 'dart:async';
import 'dart:convert';

import 'package:careerops/core/backup/backup_service.dart';
import 'package:careerops/core/database/database.dart';
import 'package:careerops/features/tasks/data/task_store.dart';
import 'package:careerops/features/jobs/data/job_store.dart';
import 'package:careerops/features/jobs/data/local_job_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup roundtrip and invalid restore preserve original data', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = BackupService(db);
    await db.saveTask(
      title: '보존할 계획',
      category: 'GENERAL',
      date: '2026-11-20',
      priority: 2,
    );
    final original = await service.export();
    await db.delete(db.tasks).go();
    await service.restore(original);
    expect((await db.select(db.tasks).get()).single.title, '보존할 계획');
    await expectLater(service.restore('{broken'), throwsFormatException);
    var bad = jsonDecode(original) as Map<String, dynamic>;
    bad['version'] = 999;
    await expectLater(service.restore(jsonEncode(bad)), throwsFormatException);
    bad = jsonDecode(original);
    bad['tables']['tasks'][0]['subjectId'] = 999;
    await expectLater(
      service.restore(jsonEncode(bad)),
      throwsA(isA<Exception>()),
    );
    expect((await db.select(db.tasks).get()).single.title, '보존할 계획');
    bad = jsonDecode(original);
    bad['tables']['tasks'][0]['scheduledDate'] = '2026-02-30';
    await expectLater(service.restore(jsonEncode(bad)), throwsFormatException);
    expect((await db.select(db.tasks).get()).single.priority, 2);
  });

  test('BUG-005 empty backup clears company and event live queries', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = BackupService(db);
    final empty = await service.export();
    await db.saveCompany(
      name: 'QA 기업',
      position: '분석',
      region: '',
      url: '',
      status: 'INTERESTED',
      note: '',
    );
    final populated = await service.export();
    final repo = LocalJobRepository(db);
    final companies = StreamIterator(repo.watchCompanies());
    final events = StreamIterator(repo.watchEvents());
    addTearDown(companies.cancel);
    addTearDown(events.cancel);
    const timeout = Duration(seconds: 5);
    expect(await companies.moveNext().timeout(timeout), isTrue);
    expect(companies.current.single.name, 'QA 기업');
    expect(await events.moveNext().timeout(timeout), isTrue);
    expect(events.current.single.toStatus, 'INTERESTED');

    final companyChanged = companies.moveNext();
    final eventChanged = events.moveNext();
    await service.restore(empty);
    expect(await db.select(db.companies).get(), isEmpty);
    expect(await db.select(db.applicationEvents).get(), isEmpty);
    expect(await companyChanged.timeout(timeout), isTrue);
    expect(companies.current, isEmpty);
    expect(await eventChanged.timeout(timeout), isTrue);
    expect(events.current, isEmpty);

    final companyRestored = companies.moveNext();
    final eventRestored = events.moveNext();
    await service.restore(populated);
    expect(await companyRestored.timeout(timeout), isTrue);
    expect(companies.current.single.name, 'QA 기업');
    expect(await eventRestored.timeout(timeout), isTrue);
    expect(events.current.single.toStatus, 'INTERESTED');
  });

  test('empty backup invalidates task and study live queries too', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = BackupService(db);
    final empty = await service.export();
    await db.saveTask(title: 'QA task', category: 'GENERAL', date: '2026-11-29', priority: 1);
    await db.into(db.subjects).insert(SubjectsCompanion.insert(
      name: 'QA subject',
      createdAt: '2026-11-29T00:00:00Z',
      updatedAt: '2026-11-29T00:00:00Z',
    ));
    final tasks = StreamIterator(db.select(db.tasks).watch());
    final subjects = StreamIterator(db.select(db.subjects).watch());
    addTearDown(tasks.cancel);
    addTearDown(subjects.cancel);
    const timeout = Duration(seconds: 5);
    expect(await tasks.moveNext().timeout(timeout), isTrue);
    expect(tasks.current.single.title, 'QA task');
    expect(await subjects.moveNext().timeout(timeout), isTrue);
    expect(subjects.current.single.name, 'QA subject');
    final taskChanged = tasks.moveNext();
    final subjectChanged = subjects.moveNext();
    await service.restore(empty);
    expect(await taskChanged.timeout(timeout), isTrue);
    expect(tasks.current, isEmpty);
    expect(await subjectChanged.timeout(timeout), isTrue);
    expect(subjects.current, isEmpty);
  });

}
