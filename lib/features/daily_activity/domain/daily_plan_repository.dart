import 'daily_plan_codec.dart';
export 'daily_plan_codec.dart';

enum ImportAction { add, unchanged, conflict, deleted }

class PlanPreviewItem {
  const PlanPreviewItem(this.task, this.action, {this.localTitle});
  final DailyPlanTask task;
  final ImportAction action;
  final String? localTitle;
}

class PlanPreview {
  PlanPreview(this.plan, List<PlanPreviewItem> items)
    : items = List.unmodifiable(items);
  final DailyPlan plan;
  final List<PlanPreviewItem> items;
  int get additions => items.where((i) => i.action == ImportAction.add).length;
}

abstract interface class DailyPlanRepository {
  Future<PlanPreview> preview(DailyPlan plan);
  /// Saves only new IDs, atomically. Changed previews must be reviewed again.
  Future<int> importConfirmed(PlanPreview confirmed);
}
