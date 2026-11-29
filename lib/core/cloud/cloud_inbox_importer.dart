import 'dart:convert';

import '../../features/daily_activity/domain/daily_plan_repository.dart';

/// Add-only cloud ingress. The local task and tombstone are authoritative after
/// the first import. Never interpret a missing or changed remote row as a delete.
class CloudInboxImporter {
  CloudInboxImporter(this.repository);
  final DailyPlanRepository repository;
  static const maxRows = 200;
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  List<DailyPlan> decodeRows(List<Map<String, dynamic>> rows, String owner) {
    if (rows.length > maxRows || !_uuid.hasMatch(owner)) {
      throw const FormatException('클라우드 수신 범위가 올바르지 않습니다.');
    }
    final grouped = <String, List<Map<String, Object?>>>{};
    final ids = <String>{};
    for (final row in rows) {
      final id = row['id'];
      final date = row['scheduled_date'];
      final due = row['due_at'];
      if (row['owner_id'] != owner ||
          id is! String ||
          !_uuid.hasMatch(id) ||
          !ids.add(id) ||
          date is! String) {
        throw const FormatException('클라우드 데이터의 소유자 또는 식별자가 올바르지 않습니다.');
      }
      String? normalizedDue;
      if (due != null) {
        if (due is! String ||
            !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(due)) {
          throw const FormatException('클라우드 마감 시각이 올바르지 않습니다.');
        }
        final parsed = DateTime.tryParse(due);
        if (parsed == null) {
          throw const FormatException('클라우드 마감 시각이 올바르지 않습니다.');
        }
        normalizedDue = parsed.toUtc().toIso8601String();
      }
      grouped.putIfAbsent(date, () => []).add({
        'externalId': 'cloud-$id',
        'title': row['title'],
        'category': row['category'],
        'priority': row['priority'],
        'dueAt': normalizedDue,
      });
    }
    return [
      for (final entry in grouped.entries)
        DailyPlanCodec.decode(jsonEncode({
          'schemaVersion': 1,
          'kind': 'careerops.daily_plan',
          'date': entry.key,
          'tasks': entry.value,
        })),
    ];
  }

  Future<int> importRows(
    List<Map<String, dynamic>> rows,
    String owner, {
    bool Function()? stillActive,
  }) async {
    final plans = decodeRows(rows, owner);
    var added = 0;
    for (final plan in plans) {
      if (stillActive?.call() == false) break;
      final preview = await repository.preview(plan);
      if (stillActive?.call() == false) break;
      added += await repository.importConfirmed(preview);
    }
    return added;
  }
}
