import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class CloudSessionVault {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class AndroidCloudSessionVault implements CloudSessionVault {
  AndroidCloudSessionVault(this.key);
  final String key;
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: key);
  @override
  Future<void> write(String value) => _storage.write(key: key, value: value);
  @override
  Future<void> clear() => _storage.delete(key: key);
}

/// Supabase owns token rotation. Only its serialized session is persisted.
/// No email/password fields or app backup records are written here.
class SecureCloudSessionStorage extends LocalStorage {
  SecureCloudSessionStorage(this.vault);
  final CloudSessionVault vault;
  Future<void> _tail = Future<void>.value();
  bool _enabled = true;
  bool get enabled => _enabled;

  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> accessToken() =>
      _serial(() async => _enabled ? await vault.read() : null);

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<void> persistSession(String persistSessionString) => _serial(() async {
    if (_enabled) await vault.write(persistSessionString);
  });

  @override
  Future<void> removePersistedSession() => _serial(vault.clear);

  /// Reject late SDK writes after logout or backup restore.
  Future<void> disableAndClear() {
    _enabled = false;
    return removePersistedSession();
  }

  void enable() => _enabled = true;
}
