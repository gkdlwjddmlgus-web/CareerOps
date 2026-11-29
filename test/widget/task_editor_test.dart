import 'package:careerops/features/tasks/presentation/task_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_repositories.dart';

void main() {
  testWidgets('editing focused title saves and closes without framework error', (tester) async {
    final repo = MemoryTaskRepository();
    addTearDown(repo.close);
    await repo.saveTask(title: '기존 제목', category: 'JOB', date: '2026-11-29', priority: 2);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => editTask(context, repo, task: repo.rows.single),
        child: const Text('편집 열기'),
      ),
    ))));
    await tester.tap(find.text('편집 열기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '수정된 제목');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('편집 열기'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.rows.single.title, '수정된 제목');
    await tester.tap(find.text('편집 열기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '취소할 제목');
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.rows.single.title, '수정된 제목');
  });
}
