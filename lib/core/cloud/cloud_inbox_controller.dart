import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_inbox_importer.dart';
import 'secure_cloud_session_storage.dart';

/// QA-only single-user, foreground/reconnect cloud inbox.
class CloudInboxController with WidgetsBindingObserver {
  CloudInboxController(this.client, this.importer, this.storage) {
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = client.auth.onAuthStateChange.listen(
      _authChanged,
      onError: (Object _, StackTrace _) {
        if (!_disposed && active.value) {
          status.value = '인증 연결 오류 · 인터넷 연결을 확인하세요.';
        }
      },
    );
  }

  final SupabaseClient client;
  final CloudInboxImporter importer;
  final SecureCloudSessionStorage storage;
  StreamSubscription<AuthState>? _authSubscription;
  final status = ValueNotifier<String>('연결 안 됨');
  final active = ValueNotifier<bool>(false);
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  Future<void> _queue = Future<void>.value();
  int _generation = 0;
  bool _restoring = false;
  bool _connecting = false;
  bool _disposed = false;
  bool _disconnecting = false;

  void _authChanged(AuthState state) {
    if (_disposed || _connecting || _restoring || _disconnecting) return;
    if (state.event == AuthChangeEvent.signedOut) {
      unawaited(_handleSignedOut());
    } else if (storage.enabled && state.session != null &&
        (state.event == AuthChangeEvent.initialSession ||
         state.event == AuthChangeEvent.signedIn ||
         state.event == AuthChangeEvent.tokenRefreshed)) {
      if (!active.value || _subscription == null) {
        unawaited(restoreSession());
      }
    }
  }

  Future<void> _handleSignedOut() async {
    _disconnecting = true;
    try {
      await pause();
      await storage.disableAndClear();
      if (!_disposed) status.value = '세션 종료 · 다시 로그인하세요.';
    } catch (_) {
      if (!_disposed) status.value = '세션 정리 실패 · 앱을 다시 시작하세요.';
    } finally {
      _disconnecting = false;
    }
  }

  /// Starts at application launch, not only when Settings is opened.
  Future<void> restoreSession() async {
    if (_disposed || _restoring || _connecting || _disconnecting ||
        !storage.enabled || client.auth.currentSession == null) {
      return;
    }
    try {
      active.value = true;
      if (_subscription == null) await _listen();
    } catch (_) {
      if (!_disposed && active.value) status.value = '자동 연결 실패 · 다시 연결하세요.';
    }
  }

  Future<void> connect(String email, String password) async {
    if (_disposed || _restoring || _connecting || _disconnecting) {
      throw StateError('다른 작업이 끝난 후 다시 연결하세요.');
    }
    _connecting = true;
    try {
      final stopping = pause();
      final ticket = _generation;
      bool allowed() => !_disposed && !_restoring && ticket == _generation;
      await stopping;
      if (!allowed()) return;
      await storage.disableAndClear();
      if (client.auth.currentSession != null) {
        await client.auth.signOut(scope: SignOutScope.local);
      }
      if (!allowed()) return;
      storage.enable();
      await client.auth.signInWithPassword(email: email, password: password);
      if (!allowed()) return;
      final session = client.auth.currentSession;
      if (session == null || client.auth.currentUser == null) {
        throw StateError('로그인하지 못했습니다.');
      }
      // Await explicit secure storage before reporting a successful login.
      await storage.persistSession(jsonEncode(session.toJson()));
      if (!allowed()) return;
      active.value = true;
      await _listen();
    } catch (_) {
      await pause();
      await storage.disableAndClear();
      if (!_disposed && !_restoring) {
        status.value = '로그인 실패 · 계정 또는 네트워크를 확인하세요.';
      }
      throw StateError('클라우드 로그인에 실패했습니다.');
    } finally {
      _connecting = false;
    }
  }

  Future<void> _listen() async {
    if (_disposed || _restoring || _disconnecting || !active.value || !storage.enabled) return;
    final generation = ++_generation;
    final previous = _subscription;
    _subscription = null;
    await previous?.cancel();
    if (_disposed || _restoring || generation != _generation || !active.value) return;
    final session = client.auth.currentSession;
    if (session != null && session.isExpired) {
      status.value = '세션 갱신 대기 · 인터넷 연결을 확인하세요.';
      return;
    }
    final owner = session?.user.id;
    if (owner == null) {
      active.value = false;
      status.value = '세션 만료 · 다시 로그인하세요.';
      return;
    }
    status.value = '클라우드 연결 중';
    bool valid() =>
        !_disposed && !_restoring && !_disconnecting && storage.enabled && active.value &&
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

  Future<void> reconnect() async {
    if (_disposed || _restoring || _disconnecting || !active.value) return;
    if (client.auth.currentSession?.isExpired == true) {
      try {
        await client.auth.refreshSession();
      } catch (_) {
        if (!_disposed && active.value) status.value = '세션 갱신 대기 · 인터넷 연결을 확인하세요.';
        return;
      }
    }
    await _listen();
  }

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
    if (_restoring || _connecting || _disconnecting) {
      throw StateError('다른 연결 작업이 끝난 후 복원하세요.');
    }
    _restoring = true;
    try {
      await pause();
      await storage.disableAndClear();
      // A restore must work offline. Clear persistence before the DB change;
      // the in-memory session cannot restart imports until explicit login.
      return await restore();
    } finally {
      _restoring = false;
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    final auth = _authSubscription;
    _authSubscription = null;
    if (auth != null) unawaited(auth.cancel().catchError((Object _) {}));
    final previous = _subscription;
    _subscription = null;
    if (previous != null) {
      unawaited(previous.cancel().catchError((Object _) {}));
    }
    active.dispose();
    status.dispose();
  }

  Future<void> disconnect() async {
    if (_restoring || _connecting || _disconnecting || _disposed) return;
    _disconnecting = true;
    try {
      await pause();
      await storage.disableAndClear();
      if (client.auth.currentSession != null) {
        try {
          await client.auth.signOut(scope: SignOutScope.local);
        } catch (_) {
          if (!_disposed) status.value = '기기 로그인 해제 · 서버 로그아웃은 확인되지 않았습니다.';
          return;
        }
      }
      if (!_disposed) status.value = '로그아웃 완료';
    } finally {
      _disconnecting = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && active.value) {
      unawaited(reconnect().catchError((Object _) {
        if (!_disposed && active.value) status.value = '재연결 실패 · 다시 시도하세요.';
      }));
    }
  }
}
