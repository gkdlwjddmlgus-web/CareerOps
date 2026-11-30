import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';

class CloudInboxCard extends ConsumerStatefulWidget {
  const CloudInboxCard({super.key});
  @override
  ConsumerState<CloudInboxCard> createState() => _CloudInboxCardState();
}

class _CloudInboxCardState extends ConsumerState<CloudInboxCard> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    await perform(context, action);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cloud = ref.watch(cloudInboxProvider);
    if (cloud == null) return const SizedBox.shrink();
    return SectionCard(
      title: '클라우드 할 일 수신 · 실험 기능',
      child: ValueListenableBuilder<bool>(
        valueListenable: cloud.active,
        builder: (context, connected, child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '개인 테스트 기기에서만 사용하세요. 최초 로그인 후 세션을 암호화해 보관하며 앱을 다시 열면 자동으로 연결합니다. 비밀번호는 저장하지 않습니다. 기존 일정 변경·삭제 및 앱에서 서버로의 전송은 지원하지 않습니다. 로그아웃해도 이미 가져온 일정은 기기에 남습니다. 백업 복원 또는 로그아웃 시 자동 로그인이 해제됩니다. 세션이 만료되거나 취소되면 다시 로그인해야 합니다.',
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder<String>(
              valueListenable: cloud.status,
              builder: (context, value, child) => Text(value),
            ),
            if (!connected) ...[
              TextField(
                controller: email,
                enabled: !busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: '테스트 계정 이메일'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: password,
                enabled: !busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: '계정 비밀번호'),
              ),
              FilledButton(
                onPressed: busy ? null : () => run(() async {
                  final address = email.text.trim();
                  final secret = password.text;
                  password.clear();
                  await cloud.connect(address, secret);
                }),
                child: const Text('로그인 및 자동 연결 시작'),
              ),
            ] else ...[
              OutlinedButton(
                onPressed: busy ? null : () => run(cloud.reconnect),
                child: const Text('다시 연결'),
              ),
              TextButton(
                onPressed: busy ? null : () => run(cloud.disconnect),
                child: const Text('로그아웃 및 수신 중지'),
              ),
            ],
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
