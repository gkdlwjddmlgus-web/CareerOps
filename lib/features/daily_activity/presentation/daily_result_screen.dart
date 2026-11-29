import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/utils/dates.dart';
import '../domain/daily_plan_repository.dart';

class DailyResultScreen extends ConsumerStatefulWidget {
  const DailyResultScreen({super.key});
  @override
  ConsumerState<DailyResultScreen> createState() => _DailyResultScreenState();
}

class _DailyResultScreenState extends ConsumerState<DailyResultScreen> {
  String date = dateKey(DateTime.now().toUtc().add(const Duration(hours: 9)));
  DailyResult? result;
  String? message;
  bool busy = false;

  Future<void> _load() async {
    setState(() { busy = true; result = null; message = null; });
    try {
      final data = await ref.read(dailyPlanRepositoryProvider).exportResult(date);
      if (mounted) setState(() => result = data);
    } catch (_) {
      if (mounted) setState(() => message = '활동 결과를 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _copy() async {
    final selected = result;
    if (selected == null || busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Clipboard.setData(ClipboardData(
        text: const JsonEncoder.withIndent('  ').convert(selected.toJson()),
      ));
      if (mounted) setState(() => message = '복사했습니다. ChatGPT에 붙여넣으세요.');
    } catch (_) {
      if (mounted) setState(() => message = '복사하지 못했습니다.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _label(String status) => switch (status) {
    'COMPLETED' => '완료',
    'DEFERRED' => '이월',
    'DELETED' => '삭제',
    _ => '미완료',
  };

  @override
  Widget build(BuildContext context) {
    final current = result;
    return Scaffold(
      appBar: AppBar(title: const Text('활동 결과 내보내기')),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('선택한 날짜의 계획 및 완료 과제를 현재 저장 상태 기준으로 확인합니다. 과거 시점의 상태를 복원하지는 않습니다.'),
          OutlinedButton(
            onPressed: busy ? null : () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.parse(date),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100, 12, 31),
              );
              if (picked != null && mounted) {
                setState(() {
                  date = dateKey(picked); result = null; message = null;
                });
              }
            },
            child: Text('기준일 (한국 시간): $date'),
          ),
          FilledButton(onPressed: busy ? null : _load, child: const Text('활동 결과 미리보기')),
          if (busy) const LinearProgressIndicator(),
          if (current != null) ...[
            Text('총 ${current.items.length}개'),
            for (final status in ['COMPLETED', 'PENDING', 'DEFERRED', 'DELETED'])
              Text('${_label(status)}: ${current.items.where((i) => i.status == status).length}개'),
            const Text('내보내기에는 과제 제목과 일정이 포함됩니다. 검토 후 복사하세요. 자동 전송은 하지 않습니다.'),
            for (final item in current.items)
              ListTile(
                title: Text(item.title ?? item.externalId ?? '삭제된 과제'),
                subtitle: Text('${_label(item.status)} · ${item.scheduledDate ?? item.originalPlanDate ?? ""}'),
              ),
            FilledButton(onPressed: busy ? null : _copy, child: const Text('결과 JSON 복사')),
          ],
          if (message != null) SelectableText(message!),
        ],
      )),
    );
  }
}
