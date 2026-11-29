import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_inbox_importer.dart';

/// QA-only single-user, foreground/reconnect cloud inbox.
class CloudInboxController with WidgetsBindingObserver {
  CloudInboxController(this.client, this.importer) {
    WidgetsBinding.instance.addObserver(this);
  }

  final SupabaseClient client;
  final CloudInboxImporter importer;
  final status = ValueNotifier<String>('연결 안 됨');
  final active = ValueNotifier<bool>(false);
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  Future<void> _queue = Future<void>.value();
  int _generation = 0;
  bool _restoring = false;
  bool _connecting = false;
  bool _disposed = false;

  Future<void> connect(String email, String password) async {
    if (_disposed || _restoring || _connecting) {
      throw StateError('다른 작업이 끝난 후 다시 연결하세요.');
    }
    _connecting = true;
    try {
      final stopping = pause();
      final ticket = _generation;
      bool allowed() => !_disposed && !_restoring && ticket == _generation;
      await stopping;
      if (!allowed()) return;
      if (client.auth.currentSession != null) {
        await client.auth.signOut();
      }
      if (!allowed()) return;
      await client.auth.signInWithPassword(email: email, password: password);
      if (!allowed()) return;
      if (client.auth.currentUser == null) {
        throw StateError('로그인하지 못했습니다.');
      }
      active.value = true;
      await _listen();
    } catch (_) {
      await pause();
      if (!_disposed && !_restoring) {
        status.value = '로그인 실패 · 계정 또는 네트워크를 확인하세요.';
      }
      throw StateError('클라우드 로그인에 실패했습니다.');
    } finally {
      _connecting = false;
    }
  }

  Future<void> _listen() async {
    if (_disposed || _restoring || !active.value) return;
    final generation = ++_generation;
    final previous = _subscription;
    _subscription = null;
    await previous?.cancel();
    if (_disposed || _restoring || generation != _generation || !active.value) return;
    final owner = client.auth.currentUser?.id;
    if (owner == null) {
      active.value = false;
      status.value = '세션 만료 · 다시 로그인하세요.';
      return;
    }
    status.value = '클라우드 연결 중';
    bool valid() =>
        !_disposed && !_restoring && active.value &&
        generation == _generation &&
        client.auth.currentUser?.id == owner;
    _subscription = client
        .from('careerops_inbox')
        .stream(primaryKey: ['id'])
        .eq('owner_id', owner)
        .order('created_at')
        .listen(
          (rows) {
            _queue = _queue.then((_) async {
              if (!valid()) return;
              try {
                final count = await importer.importRows(
                  rows, owner, stillActive: valid,
                );
                if (valid()) {
                  status.value = '수신 완료 · 새 할 일 $count건';
                }
              } catch (_) {
                if (valid()) status.value = '수신 실패 · 재연결을 시도하세요.';
              }
            });
          },
          onError: (Object error, StackTrace stack) {
            if (valid()) status.value = '연결 오류 · 재연결을 시도하세요.';
          },
          onDone: () {
            if (valid()) status.value = '연결 종료 · 재연결을 시도하세요.';
          },
        );
  }

  Future<void> reconnect() => _listen();

  /// Stop and drain imports before a local backup restore. Remains disabled
  /// until the user signs in again. Never writes data back to the server.
  Future<void> pause() async {
    if (_disposed) return;
    active.value = false;
    _generation++;
    final previous = _subscription;
    _subscription = null;
    await previous?.cancel();
    await _queue;
    if (!_disposed) status.value = '연결 안 됨';
  }

  Future<T> withRestorePaused<T>(Future<T> Function() restore) async {
    if (_restoring) throw StateError('복원이 진행 중입니다.');
    _restoring = true;
    try {
      await pause();
      return await restore();
    } finally {
      _restoring = false;
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    final previous = _subscription;
    _subscription = null;
    if (previous != null) {
      unawaited(previous.cancel().catchError((Object _) {}));
    }
    active.dispose();
    status.dispose();
  }

  Future<void> disconnect() async {
    await pause();
    if (client.auth.currentSession != null) await client.auth.signOut();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && active.value) {
      unawaited(_listen().catchError((Object _) {
        if (!_disposed && active.value) status.value = '재연결 실패 · 다시 시도하세요.';
      }));
    }
  }
}
