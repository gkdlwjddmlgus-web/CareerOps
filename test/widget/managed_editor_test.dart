import 'package:careerops/features/study/presentation/study_screen.dart';
import 'package:careerops/features/study/domain/study_repository.dart';
import 'package:careerops/features/jobs/presentation/jobs_screen.dart';
import 'package:careerops/features/jobs/domain/job_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_repositories.dart';

class RecordingStudy extends FakeStudyRepository {
  final writes = <String>[];
  @override
  Future<void> saveSubject({Subject? existing, required String name,
    required String description, required int targetMinutes}) async {
    writes.add(name);
  }
  @override
  Future<void> saveUnit(int subjectId, String title, {StudyUnit? existing}) async {
    writes.add(title);
  }
  @override
  Future<void> manual({required int subjectId, required DateTime startedAt,
    required int seconds, required String note}) async {
    writes.add('$seconds');
  }
}

class RecordingJob extends FakeJobRepository {
  final writes = <String>[];
  final positions = <String>[];
  @override
  Future<void> saveCompany({Company? existing, required String name,
    required String position, required String region, required String url,
    required String status, required String note, String? deadline}) async {
    writes.add(name);
    positions.add(position);
  }
}

Future<void> exercise(WidgetTester tester, void Function(BuildContext) open,
    String input, List<String> writes, String expected) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
    builder: (context) => TextButton(
      onPressed: () => open(context), child: const Text('열기'),
    ),
  ))));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).first, input);
  await tester.tap(find.text('저장'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.byType(AlertDialog), findsNothing);
  expect(writes, [expected]);
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).first, input);
  await tester.tap(find.text('취소'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.byType(AlertDialog), findsNothing);
  expect(writes, [expected]);
}

void main() {
  const subject = Subject(id: 1, name: 'API', description: '',
    targetMinutes: 0, createdAt: '', updatedAt: '');
  testWidgets('subject save and cancel while focused', (tester) async {
    final repo = RecordingStudy();
    await exercise(tester, (c) => editSubject(c, repo), 'API 디자인', repo.writes, 'API 디자인');
  });
  testWidgets('unit save and cancel while focused', (tester) async {
    final repo = RecordingStudy();
    await exercise(tester, (c) => editUnit(c, repo, 1), '4장', repo.writes, '4장');
  });
  testWidgets('manual session save and cancel while focused', (tester) async {
    final repo = RecordingStudy();
    await exercise(tester, (c) => manualSession(c, repo, subject), '10', repo.writes, '600');
  });
  testWidgets('company save and cancel while focused', (tester) async {
    final repo = RecordingJob();
    await exercise(tester, (c) => editCompany(c, repo), 'QA 기업', repo.writes, 'QA 기업');
  });
  testWidgets('BUG-004 company field focus changes before saving', (tester) async {
    final repo = RecordingJob();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => editCompany(context, repo),
        child: const Text('열기'),
      ),
    ))));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'QA 기업');
    await tester.pumpAndSettle();
    await tester.tap(fields.at(1));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '데이터');
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '데이터 분석');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(repo.writes, isEmpty);
    await tester.ensureVisible(fields.at(2));
    await tester.enterText(fields.at(2), '부산');
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.at(1));
    await tester.enterText(fields.at(1), '데이터 분석가');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.writes, ['QA 기업']);
    expect(repo.positions, ['데이터 분석가']);
  });

}
