import 'package:careerops/core/cloud/cloud_inbox_importer.dart';
import 'package:careerops/core/database/database.dart';
import 'package:careerops/features/daily_activity/data/local_daily_plan_repository.dart';
import 'package:careerops/features/tasks/data/task_store.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const owner = '11111111-1111-4111-8111-111111111111';
const other = '22222222-2222-4222-8222-222222222222';
const id = '33333333-3333-4333-8333-333333333333';

Map<String, dynamic> row({String title = 'Cloud task', String user = owner}) => {
  'id': id, 'owner_id': user, 'title': title,
  'category': 'STUDY', 'priority': 2, 'scheduled_date': '2026-11-29',
  'due_at': '2026-11-29T09:00:00+00:00',
};

void main() {
  late AppDatabase db;
  late CloudInboxImporter importer;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    importer = CloudInboxImporter(LocalDailyPlanRepository(db));
  });
  tearDown(() => db.close());

  test('cloud import updates task data and is idempotent', () async {
    expect(await importer.importRows([row()], owner), 1);
    expect(await importer.importRows([row()], owner), 0);
    final task = (await db.select(db.tasks).get()).single;
    expect(task.title, 'Cloud task');
    expect(task.scheduledDate, '2026-11-29');
    expect(task.dueAt, '2026-11-29T09:00:00.000Z');
  });

  test('cloud replay cannot overwrite completion or revive deletion', () async {
    await importer.importRows([row()], owner);
    final task = (await db.select(db.tasks).get()).single;
    await db.completeTask(task, true);
    expect(await importer.importRows([row(title: 'Remote change')], owner), 0);
    expect((await db.select(db.tasks).get()).single.isCompleted, isTrue);
    expect((await db.select(db.tasks).get()).single.title, 'Cloud task');
    await db.deleteTask(task.id);
    expect(await importer.importRows([row()], owner), 0);
    expect(await db.select(db.tasks).get(), isEmpty);
  });

  test('wrong owner, duplicate, invalid data and stopped import fail safely', () async {
    await expectLater(importer.importRows([row(user: other)], owner), throwsFormatException);
    await expectLater(importer.importRows([row(), row()], owner), throwsFormatException);
    await expectLater(importer.importRows([row()..['priority'] = 8], owner), throwsFormatException);
    expect(await importer.importRows([row()], owner, stillActive: () => false), 0);
    expect(await db.select(db.tasks).get(), isEmpty);
  });
}
