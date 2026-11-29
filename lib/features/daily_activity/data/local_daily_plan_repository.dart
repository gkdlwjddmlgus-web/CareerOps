import 'package:drift/drift.dart';

import '../../../core/database/database.dart';
import '../../../core/utils/dates.dart';
import '../domain/daily_plan_repository.dart';

class LocalDailyPlanRepository implements DailyPlanRepository {
  LocalDailyPlanRepository(this.db);
  final AppDatabase db;

  Future<PlanPreview> _preview(DailyPlan plan) async {
    final items = <PlanPreviewItem>[];
    for (final task in plan.tasks) {
      final link = await db.customSelect(
        'SELECT task_id FROM daily_plan_links WHERE external_id = ?',
        variables: [Variable<String>(task.externalId)],
      ).getSingleOrNull();
      if (link == null) {
        items.add(PlanPreviewItem(task, ImportAction.add));
        continue;
      }
      final id = link.readNullable<int>('task_id');
      if (id == null) {
        items.add(PlanPreviewItem(task, ImportAction.deleted));
        continue;
      }
      final current = await (db.select(db.tasks)..where((t) => t.id.equals(id)))
          .getSingle();
      final same = current.title == task.title &&
          current.category == task.category &&
          current.priority == task.priority &&
          current.scheduledDate == plan.date &&
          current.dueAt == task.dueAt;
      items.add(PlanPreviewItem(task,
        same ? ImportAction.unchanged : ImportAction.conflict,
        localTitle: current.title,
      ));
    }
    return PlanPreview(plan, items);
  }

  @override
  Future<PlanPreview> preview(DailyPlan plan) =>
      db.transaction(() => _preview(plan));

  @override
  Future<int> importConfirmed(PlanPreview confirmed) => db.transaction(() async {
    final fresh = await _preview(confirmed.plan);
    if (fresh.items.length != confirmed.items.length) {
      throw StateError('계획을 다시 미리보기 하세요.');
    }
    for (var i = 0; i < fresh.items.length; i++) {
      if (fresh.items[i].action != confirmed.items[i].action ||
          fresh.items[i].task.externalId != confirmed.items[i].task.externalId ||
          fresh.items[i].localTitle != confirmed.items[i].localTitle) {
        throw StateError('저장 상태가 변경되었습니다. 다시 미리보기 하세요.');
      }
    }
    var count = 0;
    for (final item in fresh.items) {
      if (item.action != ImportAction.add) continue;
      final task = item.task;
      final now = utcNow();
      final id = await db.into(db.tasks).insert(TasksCompanion.insert(
        title: task.title,
        category: task.category,
        scheduledDate: fresh.plan.date,
        dueAt: Value(task.dueAt),
        priority: Value(task.priority),
        createdAt: now,
        updatedAt: now,
      ));
      await db.customStatement(
        'INSERT INTO daily_plan_links (external_id, task_id, plan_date) VALUES (?, ?, ?)',
        [task.externalId, id, fresh.plan.date],
      );
      count++;
    }
    return count;
  });
}
