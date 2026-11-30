import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/cloud/cloud_inbox_controller.dart';
import 'core/cloud/cloud_inbox_importer.dart';
import 'core/cloud/secure_cloud_session_storage.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'core/notifications/notification_service.dart';
import 'app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final backend = AndroidNotificationBackend();
  String? initialPayload;
  var started = false;
  String? startupError;
  void open(String payload) {
    if (!RegExp(r'^/(task|company)/[1-9][0-9]*$').hasMatch(payload)) return;
    if (started) {
      appRouter.go(payload);
    } else {
      initialPayload = payload;
    }
  }

  try {
    await backend.initialize(open);
  } catch (error) {
    startupError = '$error';
  }
  const cloudUrl = String.fromEnvironment('CAREEROPS_CLOUD_URL');
  const cloudKey = String.fromEnvironment('CAREEROPS_CLOUD_KEY');
  SupabaseClient? cloudClient;
  SecureCloudSessionStorage? cloudStorage;
  if (cloudUrl.isNotEmpty && cloudKey.startsWith('sb_publishable_')) {
    try {
      final storage = SecureCloudSessionStorage(
        AndroidCloudSessionVault('careerops.cloud.session.$cloudUrl'),
      );
      await Supabase.initialize(
        url: cloudUrl,
        publishableKey: cloudKey,
        authOptions: FlutterAuthClientOptions(
          localStorage: storage,
          detectSessionInUri: false,
        ),
      );
      cloudClient = Supabase.instance.client;
      cloudStorage = storage;
    } catch (_) {
      // Fail open for the local app, not for cloud access.
      cloudClient = null;
    }
  }
  final client = cloudClient;
  final storage = cloudStorage;
  final container = ProviderContainer(
    overrides: [
      notificationBackendProvider.overrideWithValue(backend),
      if (client != null && storage != null)
        cloudInboxProvider.overrideWith((ref) {
          final controller = CloudInboxController(
            client,
            CloudInboxImporter(ref.watch(dailyPlanRepositoryProvider)),
            storage,
          );
          ref.onDispose(controller.dispose);
          return controller;
        }),
    ],
  );
  final service = container.read(notificationServiceProvider);
  if (service is NotificationService) service.lastError.value = startupError;
  service.watch();
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const CareerOpsApp(),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    started = true;
    final cloud = container.read(cloudInboxProvider);
    if (cloud != null) unawaited(cloud.restoreSession());
    if (initialPayload != null) appRouter.go(initialPayload!);
  });
}
