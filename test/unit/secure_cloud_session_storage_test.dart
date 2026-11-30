import 'dart:async';

import 'package:careerops/core/cloud/secure_cloud_session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeVault implements CloudSessionVault {
  String? value;
  Completer<void>? gate;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String next) async {
    await gate?.future;
    value = next;
  }
  @override
  Future<void> clear() async { value = null; }
}

void main() {
  test('SDK session survives a new storage instance and can be refreshed', () async {
    final vault = FakeVault();
    final first = SecureCloudSessionStorage(vault);
    expect(await first.hasAccessToken(), isFalse);
    await first.persistSession('fake-session');
    final restarted = SecureCloudSessionStorage(vault);
    expect(await restarted.accessToken(), 'fake-session');
    await restarted.persistSession('rotated-session');
    expect(await restarted.accessToken(), 'rotated-session');
  });

  test('logout or restore clears session and rejects late writes', () async {
    final vault = FakeVault();
    final storage = SecureCloudSessionStorage(vault);
    await storage.persistSession('fake-session');
    await storage.disableAndClear();
    await storage.persistSession('late-token');
    expect(await storage.hasAccessToken(), isFalse);
    expect(await SecureCloudSessionStorage(vault).hasAccessToken(), isFalse);
    storage.enable();
    await storage.persistSession('explicit-login');
    expect(await storage.accessToken(), 'explicit-login');
  });

  test('clear drains an in-flight write before returning', () async {
    final vault = FakeVault()..gate = Completer<void>();
    final storage = SecureCloudSessionStorage(vault);
    final writing = storage.persistSession('in-flight-token');
    await Future<void>.delayed(Duration.zero);
    final clearing = storage.disableAndClear();
    vault.gate!.complete();
    await writing;
    await clearing;
    expect(vault.value, isNull);
  });
}
