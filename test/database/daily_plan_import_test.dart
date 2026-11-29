import 'dart:convert';

import 'package:careerops/core/backup/backup_service.dart';
import 'package:careerops/core/database/database.dart';
import 'package:careerops/features/daily_activity/data/local_daily_plan_repository.dart';
import 'package:careerops/features/daily_activity/domain/daily_plan_repository.dart';
import 'package:careerops/features/tasks/data/task_store.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

DailyPlan sample({String title = '학습', String id = 'test-01'}) =>
    DailyPlanCodec.decode(jsonEncode({
      'schemaVersion': 1,
      'kind': 'careerops.daily_plan',
      'date': '2026-11-29',
      'tasks': [{'externalId': id, 'title': title, 'category': 'STUDY', 'priority': 2}],
    }));

void main() {
  late AppDatabase db;
  late LocalDailyPlanRepository repo;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LocalDailyPlanRepository(db);
  });
  tearDown(() => db.close());

  test('preview does not write; confirmed import is idempotent', () async {
    final first = await repo.preview(sample());
    expect(first.additions, 1);
    expect(await db.select(db.tasks).get(), isEmpty);
    expect(await repo.importConfirmed(first), 1);
    final again = await repo.preview(sample());
    expect(again.items.single.action, ImportAction.unchanged);
    expect(await repo.importConfirmed(again), 0);
    expect(await db.select(db.tasks).get(), hasLength(1));
  });

  test('completed task and conflicting revision are preserved', () async {
    await repo.importConfirmed(await repo.preview(sample()));
    final task = (await db.select(db.tasks).get()).single;
    await db.completeTask(task, true);
    final changed = await repo.preview(sample(title: '수정된 제목'));
    expect(changed.items.single.action, ImportAction.conflict);
    expect(await repo.importConfirmed(changed), 0);
    final saved = (await db.select(db.tasks).get()).single;
    expect(saved.title, '학습');
    expect(saved.isCompleted, isTrue);
  });

  test('deleted task is not recreated', () async {
    await repo.importConfirmed(await repo.preview(sample()));
    await db.deleteTask((await db.select(db.tasks).get()).single.id);
    final again = await repo.preview(sample());
    expect(again.items.single.action, ImportAction.deleted);
    expect(await repo.importConfirmed(again), 0);
    expect(await db.select(db.tasks).get(), isEmpty);
  });

  test('stale confirmation aborts', () async {
    final first = await repo.preview(sample());
    await repo.importConfirmed(first);
    await expectLater(repo.importConfirmed(first), throwsStateError);
    expect(await db.select(db.tasks).get(), hasLength(1));
  });

  test('backup restores identity and tombstones', () async {
    await repo.importConfirmed(await repo.preview(sample()));
    await repo.importConfirmed(await repo.preview(sample(id: 'test-02')));
    await db.deleteTask((await db.select(db.tasks).get()).last.id);
    final service = BackupService(db);
    final text = await service.export();
    await service.restore(text);
    expect((await repo.preview(sample())).items.single.action, ImportAction.unchanged);
    expect((await repo.preview(sample(id: 'test-02'))).items.single.action, ImportAction.deleted);
  });

  test('legacy backup remains restorable with empty links', () async {
    await repo.importConfirmed(await repo.preview(sample()));
    final service = BackupService(db);
    final backup = jsonDecode(await service.export()) as Map<String, dynamic>;
    backup['schemaVersion'] = 1;
    (backup['tables'] as Map<String, dynamic>).remove('daily_plan_links');
    await service.restore(jsonEncode(backup));
    expect(await db.select(db.tasks).get(), hasLength(1));
    expect(await db.customSelect('SELECT * FROM daily_plan_links').get(), isEmpty);
  });

  test('failed import rolls back prior inserts', () async {
    final good = sample().tasks.single;
    final invalid = DailyPlanTask(externalId: 'bad', title: '잘못된 우선순위', category: 'STUDY', priority: 9);
    final plan = DailyPlan(date: '2026-11-29', tasks: [good, invalid]);
    await expectLater(repo.importConfirmed(await repo.preview(plan)), throwsA(isA<Exception>()));
    expect(await db.select(db.tasks).get(), isEmpty);
    expect(await db.customSelect('SELECT * FROM daily_plan_links').get(), isEmpty);
  });

  test('result includes imported, manual, moved and deleted tasks', () async {
    for (final id in ['done', 'moved', 'deleted', 'pending']) {
      await repo.importConfirmed(await repo.preview(sample(id: id, title: id)));
    }
    final rows = {for (final row in await db.select(db.tasks).get()) row.title: row};
    await db.completeTask(rows['done']!, true);
    await db.customStatement('UPDATE tasks SET completed_at = ? WHERE id = ?', ['2026-11-29T09:00:00.000Z', rows['done']!.id]);
    await db.moveTask(rows['moved']!, '2026-11-30');
    await db.deleteTask(rows['deleted']!.id);
    await db.saveTask(title: 'manual', category: 'GENERAL', date: '2026-11-29', priority: 1);
    await db.saveTask(title: 'outside', category: 'GENERAL', date: '2026-12-10', priority: 1);
    final result = await repo.exportResult('2026-11-29');
    final byId = {for (final item in result.items) item.externalId: item};
    expect(result.items, hasLength(5));
    expect(byId['done']!.status, 'COMPLETED');
    expect(byId['done']!.completedAt, isNotNull);
    expect(byId['moved']!.status, 'DEFERRED');
    expect(byId['moved']!.scheduledDate, '2026-11-30');
    expect(byId['deleted']!.status, 'DELETED');
    expect(byId['deleted']!.title, isNull);
    expect(byId['pending']!.status, 'PENDING');
    expect(byId[null]!.title, 'manual');
    expect(result.toJson()['kind'], 'careerops.daily_result');
    expect((await repo.exportResult('2026-11-30')).items.single.status, 'PENDING');
  });

  test('empty result and invalid dates', () async {
    expect((await repo.exportResult('2026-11-29')).items, isEmpty);
    await expectLater(repo.exportResult('2026-02-30'), throwsFormatException);
  });
}
