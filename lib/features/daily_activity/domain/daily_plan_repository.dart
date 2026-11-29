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
  Future<DailyResult> exportResult(String date);
}

class DailyResult {
  DailyResult({required this.date, required this.generatedAt, required List<DailyResultItem> items})
    : items = List.unmodifiable(items);
  final String date;
  final String generatedAt;
  final List<DailyResultItem> items;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'kind': 'careerops.daily_result',
    'date': date,
    'timeZone': 'Asia/Seoul',
    'generatedAt': generatedAt,
    'tasks': items.map((item) => item.toJson()).toList(),
  };
}

class DailyResultItem {
  const DailyResultItem({
    this.externalId,
    this.originalPlanDate,
    this.title,
    this.category,
    this.scheduledDate,
    this.dueAt,
    this.priority,
    this.completedAt,
    required this.status,
  });
  final String? externalId;
  final String? originalPlanDate;
  final String? title;
  final String? category;
  final String? scheduledDate;
  final String? dueAt;
  final int? priority;
  final String? completedAt;
  final String status;
  Map<String, Object?> toJson() => {
    'externalId': externalId,
    'originalPlanDate': originalPlanDate,
    'title': title,
    'category': category,
    'scheduledDate': scheduledDate,
    'dueAt': dueAt,
    'priority': priority,
    'completedAt': completedAt,
    'status': status,
  };
}
