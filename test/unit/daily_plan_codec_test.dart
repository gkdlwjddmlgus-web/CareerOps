import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:careerops/features/daily_activity/domain/daily_plan_codec.dart';

Map<String, dynamic> task() => {
  'externalId': 'demo-1',
  'title': ' 예시 작업 ',
  'category': 'STUDY',
  'priority': 2,
  'dueAt': '2026-12-01T18:00:00+09:00',
};

Map<String, dynamic> plan([List<dynamic>? tasks]) => {
  'schemaVersion': 1,
  'kind': 'careerops.daily_plan',
  'date': '2026-12-01',
  'tasks': tasks ?? [task()],
};

void main() {
  test('valid plan, trimmed title and UTC deadline', () {
    final result = DailyPlanCodec.decode(jsonEncode(plan()));
    expect(result.date, '2026-12-01');
    expect(result.tasks.single.title, '예시 작업');
    expect(result.tasks.single.externalId, 'demo-1');
    expect(result.tasks.single.dueAt, '2026-12-01T09:00:00.000Z');
  });

  test('empty plan is valid, including rest days', () {
    expect(DailyPlanCodec.decode(jsonEncode(plan([]))).tasks, isEmpty);
  });

  test('null deadline is valid', () {
    final result = DailyPlanCodec.decode(jsonEncode(plan([
      {...task(), 'dueAt': null},
    ])));
    expect(result.tasks.single.dueAt, isNull);
  });

  test('reject malformed JSON, unsupported version and invalid date', () {
    for (final input in [
      '{',
      jsonEncode({...plan(), 'schemaVersion': 2}),
      jsonEncode({...plan(), 'date': '2026-02-30'}),
      jsonEncode({...plan(), 'kind': 'other'}),
    ]) {
      expect(() => DailyPlanCodec.decode(input), throwsFormatException);
    }
  });

  test('reject duplicate external IDs', () {
    expect(() => DailyPlanCodec.decode(jsonEncode(plan([task(), task()]))),
        throwsFormatException);
  });

  test('reject invalid task fields', () {
    for (final patch in [
      {'externalId': ''},
      {'title': '   '},
      {'category': 'OTHER'},
      {'priority': 3},
      {'priority': 1.0},
      {'dueAt': '2026-02-30T18:00:00+09:00'},
      {'dueAt': '2026-12-01T24:00:00+09:00'},
      {'dueAt': '2026-12-01T18:00:00'},
    ]) {
      expect(() => DailyPlanCodec.decode(jsonEncode(plan([
        {...task(), ...patch},
      ]))), throwsFormatException);
    }
  });

  test('reject oversized input and task count', () {
    expect(() => DailyPlanCodec.decode(
      List.filled(DailyPlanCodec.maxInputLength + 1, 'a').join(),
    ), throwsFormatException);
    expect(() => DailyPlanCodec.decode(jsonEncode(plan(
      List.generate(DailyPlanCodec.maxTasks + 1, (_) => task()),
    ))), throwsFormatException);
  });

  test('parsed tasks cannot be modified', () {
    final result = DailyPlanCodec.decode(jsonEncode(plan()));
    expect(() => result.tasks.clear(), throwsUnsupportedError);
  });
}
