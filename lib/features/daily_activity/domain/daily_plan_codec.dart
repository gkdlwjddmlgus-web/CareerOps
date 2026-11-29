import 'dart:convert';

/// Versioned, offline interchange contract. No persistence or network access.
class DailyPlan {
  DailyPlan({required this.date, required List<DailyPlanTask> tasks})
    : tasks = List.unmodifiable(tasks);

  final String date;
  final List<DailyPlanTask> tasks;
}

class DailyPlanTask {
  const DailyPlanTask({
    required this.externalId,
    required this.title,
    required this.category,
    required this.priority,
    this.dueAt,
  });

  final String externalId;
  final String title;
  final String category;
  final int priority;
  final String? dueAt;
}

class DailyPlanCodec {
  static const maxTasks = 200;
  static const maxInputLength = 200000;
  static const categories = {'GENERAL', 'STUDY', 'JOB'};
  static final _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,80}$');
  static final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _duePattern = RegExp(
    r'^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,6})?(?:Z|\+09:00)$',
  );

  static bool _validDate(String value) {
    if (!_datePattern.hasMatch(value)) return false;
    final parsed = DateTime.tryParse('${value}T00:00:00Z');
    return parsed != null &&
        parsed.year >= 2000 &&
        parsed.year <= 2100 &&
        parsed.toIso8601String().substring(0, 10) == value;
  }

  static DailyPlan decode(String input) {
    if (input.length > maxInputLength) {
      throw const FormatException('입력 크기 제한 초과');
    }
    final Object? raw;
    try {
      raw = jsonDecode(input);
    } on FormatException {
      throw const FormatException('올바른 JSON이 아닙니다.');
    }
    if (raw is! Map<String, dynamic> ||
        raw['schemaVersion'] is! int ||
        raw['schemaVersion'] != 1 ||
        raw['kind'] != 'careerops.daily_plan') {
      throw const FormatException('지원하지 않는 교환 규격입니다.');
    }
    final date = raw['date'];
    if (date is! String || !_validDate(date)) {
      throw const FormatException('계획 날짜가 올바르지 않습니다.');
    }
    final entries = raw['tasks'];
    if (entries is! List || entries.length > maxTasks) {
      throw const FormatException('할 일 목록이 올바르지 않습니다.');
    }
    final ids = <String>{};
    final tasks = <DailyPlanTask>[];
    for (var index = 0; index < entries.length; index++) {
      final entry = entries[index];
      Never invalid(String field) =>
          throw FormatException('할 일 ${index + 1}: $field 오류');
      if (entry is! Map<String, dynamic>) invalid('형식');
      final id = entry['externalId'];
      final title = entry['title'];
      final category = entry['category'];
      final priority = entry['priority'];
      final dueAt = entry['dueAt'];
      if (id is! String || !_idPattern.hasMatch(id) || !ids.add(id)) {
        invalid('식별자 또는 중복');
      }
      if (title is! String || title.trim().isEmpty || title.trim().length > 200) {
        invalid('제목');
      }
      if (category is! String || !categories.contains(category)) {
        invalid('유형');
      }
      if (priority is! int || priority < 0 || priority > 2) {
        invalid('우선순위');
      }
      String? normalizedDue;
      if (dueAt != null) {
        if (dueAt is! String ||
            !_duePattern.hasMatch(dueAt) ||
            !_validDate(dueAt.substring(0, 10))) {
          invalid('마감 시각');
        }
        final parsed = DateTime.tryParse(dueAt);
        if (parsed == null) invalid('마감 시각');
        normalizedDue = parsed.toUtc().toIso8601String();
      }
      tasks.add(DailyPlanTask(
        externalId: id,
        title: title.trim(),
        category: category,
        priority: priority,
        dueAt: normalizedDue,
      ));
    }
    return DailyPlan(date: date, tasks: tasks);
  }
}
