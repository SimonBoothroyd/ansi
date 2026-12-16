/// Push's providers: the device's side, this device's id, and the home's
/// `push_device` rows.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/sync/database.dart';
import '../../../core/sync/session.dart';
import '../domain/push.dart';
import '../domain/push_device_repository.dart';
import '../domain/push_ports.dart';
import 'android_push_platform.dart';
import 'prefs_push_device_id_store.dart';
import 'push_device_repository_impl.dart';
import 'web_push_platform.dart'
    if (dart.library.js_interop) 'web_push_platform_web.dart';

part 'push_providers.g.dart';

/// Firebase on Android, the push worker in a browser; nothing elsewhere.
@Riverpod(keepAlive: true)
PushPlatform pushPlatform(Ref ref) => kIsWeb
    ? WebPushPlatform(vapidPublicKey: Env.vapidPublicKey)
    : AndroidPushPlatform();

@Riverpod(keepAlive: true)
PushDeviceIdStore pushDeviceIdStore(Ref ref) => const PrefsPushDeviceIdStore();

/// This home's devices. Read only behind the auth gate.
@Riverpod(keepAlive: true)
PushDeviceRepository pushDeviceRepository(Ref ref) =>
    SupabasePushDeviceRepository(
      ref.watch(databaseProvider),
      ref.watch(supabaseClientProvider),
      householdId: ref.watch(currentHouseholdIdProvider),
    );

/// The home's live devices, with their people's names.
@riverpod
Stream<List<PushDeviceRow>> pushDevices(Ref ref) =>
    ref.watch(pushDeviceRepositoryProvider).watchDevices();

/// Signing out of this device: it rings for this person no more. The row is
/// forgotten on the server and the address at the push service; both are
/// best-effort, as a sign-out must never wait on the network (a device the
/// push service has dropped is forgotten at the next send anyway).
Future<void> forgetPushDevice(Ref ref) async {
  if (!Env.isConfigured) return;
  try {
    final id = await ref.read(pushDeviceIdStoreProvider).read();
    if (id == null) return;
    await Future.wait([
      ref.read(pushDeviceRepositoryProvider).forgetDevice(id),
      ref.read(pushPlatformProvider).forget(),
    ]).timeout(const Duration(seconds: 5));
    // Offline, or no Firebase: nothing to forget that will ring.
    // ignore: avoid_catches_without_on_clauses
  } catch (error) {
    debugPrint('push: not forgotten ($error)');
  }
}
