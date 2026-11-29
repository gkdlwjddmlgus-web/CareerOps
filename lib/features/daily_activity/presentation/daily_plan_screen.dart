import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/daily_plan_repository.dart';

class DailyPlanScreen extends ConsumerStatefulWidget {
  const DailyPlanScreen({super.key});
  @override
  ConsumerState<DailyPlanScreen> createState() => _DailyPlanScreenState();
}

class _DailyPlanScreenState extends ConsumerState<DailyPlanScreen> {
  final input = TextEditingController();
  PlanPreview? preview;
  bool busy = false;
  String? message;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _preview() async {
    setState(() { busy = true; preview = null; message = null; });
    try {
      final plan = DailyPlanCodec.decode(input.text);
      final result = await ref.read(dailyPlanRepositoryProvider).preview(plan);
      if (mounted) setState(() => preview = result);
    } on FormatException catch (e) {
      if (mounted) setState(() => message = e.message);
    } catch (_) {
      if (mounted) setState(() => message = '계획을 확인하지 못했습니다.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    final reviewed = preview;
    if (reviewed == null || busy || reviewed.additions == 0) return;
    setState(() { busy = true; message = null; });
    try {
      final count = await ref.read(dailyPlanRepositoryProvider).importConfirmed(reviewed);
      if (mounted) {
        setState(() {
          message = '$count개 할 일을 추가했습니다. 기존 항목은 유지했습니다.';
          preview = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          preview = null;
          message = '저장하지 못했습니다. 다시 미리보기 해 주세요.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _paste() async {
    setState(() { busy = true; preview = null; message = null; });
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final value = data?.text;
      if (value == null || value.length > DailyPlanCodec.maxInputLength) {
        setState(() => message = '클립보드가 비어 있거나 입력 제한을 초과했습니다.');
        return;
      }
      setState(() => input.text = value);
    } catch (_) {
      if (mounted) setState(() => message = '붙여넣지 못했습니다.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _label(ImportAction action) => switch (action) {
    ImportAction.add => '추가 예정',
    ImportAction.unchanged => '이미 등록됨',
    ImportAction.conflict => '차이 있음 · 기존 유지',
    ImportAction.deleted => '삭제됨 · 복구하지 않음',
  };

  @override
  Widget build(BuildContext context) {
    final current = preview;
    return Scaffold(
      appBar: AppBar(title: const Text('일일 계획 가져오기')),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('ChatGPT에서 생성한 일일 계획 JSON을 붙여넣으세요. 미리보기에서는 저장하지 않습니다.'),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: busy ? null : _paste, child: const Text('클립보드 붙여넣기')),
          TextField(
            controller: input,
            enabled: !busy,
            minLines: 4,
            maxLines: 8,
            maxLength: DailyPlanCodec.maxInputLength,
            decoration: const InputDecoration(labelText: '계획 JSON'),
            onChanged: (_) => setState(() { preview = null; message = null; }),
          ),
          FilledButton(onPressed: busy ? null : _preview, child: const Text('미리보기')),
          if (busy) const LinearProgressIndicator(),
          if (message != null) Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(message!),
          ),
          if (current != null) ...[
            Text('${current.plan.date} · 전체 ${current.items.length}개 · 신규 ${current.additions}개'),
            const Text('기존 완료 상태와 수정 내용은 변경하지 않습니다. 차이가 있는 항목은 기존 할 일에서 직접 수정하세요.'),
            for (final item in current.items)
              ListTile(
                title: Text(item.task.title),
                subtitle: Text('${_label(item.action)} · 우선순위 ${item.task.priority} · 마감 ${item.task.dueAt == null ? "없음" : DateTime.parse(item.task.dueAt!).toLocal()}'
                    '${item.localTitle == null ? "" : "\n기존: ${item.localTitle}"}'),
              ),
            FilledButton(
              onPressed: busy || current.additions == 0 ? null : _save,
              child: Text('신규 ${current.additions}개 저장'),
            ),
          ],
        ],
      )),
    );
  }
}
