/// Push on this device: registering it while someone is signed in, and
/// answering a tap or a button on what the server pushed.
///
/// [PushRunner] registers this device with its person's home once a session
/// is ready, again on the way back to the app (at most hourly) and whenever
/// the push service hands it a new address. A phone registers by itself; a
/// browser only once *Ring on this phone* has been turned on there, as it
/// must ask for notifications from a tap.
///
/// A feast timer's buttons: **Stop** ticks its job and **+1 min** makes its
/// timer a minute longer, each everywhere. A tap opens the feast, or the
/// push's `route`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/router/app_router.dart';
import '../../../core/sync/session.dart';
import '../../feast/data/feast_providers.dart';
import '../../feast/domain/feast_live.dart';
import '../../feast/domain/feast_plan.dart';
import '../../feast/domain/feast_repository.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../timers/data/timer_providers.dart';
import '../../timers/domain/cook_timer.dart';
import '../data/push_providers.dart';
import '../domain/push.dart';

part 'push_runner.g.dart';

/// How often a device that is already registered says so again: its
/// address, its zone and that it is still about.
const kPushRefreshEvery = Duration(hours: 1);

/// What push is on this device: whether it can be reached at all, and its
/// row's id once registered.
@immutable
class PushHere {
  const PushHere({
    required this.available,
    this.deviceId,
    this.signedIn = true,
    this.form = PushForm.phone,
  });

  /// What this device is, for *Ring on this phone / tablet / computer*.
  final PushForm form;

  /// Someone is signed in, so the home's devices can be read.
  final bool signedIn;

  /// This build and device can take push: *Ring on this phone* is offered.
  final bool available;

  /// Its `push_device` id, once it has registered while signed in.
  final String? deviceId;

  static const none = PushHere(available: false, signedIn: false);
}

@Riverpod(keepAlive: true)
class PushRunner extends _$PushRunner {
  bool _initialised = false;
  DateTime? _lastRegistered;
  bool _registering = false;

  @override
  PushHere build() {
    // No cloud (dev, tests): no session to register under.
    if (!Env.isConfigured) return PushHere.none;
    final session = ref.watch(sessionControllerProvider);
    if (session is! SessionReady) {
      _lastRegistered = null;
      return PushHere.none;
    }
    final platform = ref.watch(pushPlatformProvider);
    if (!platform.available) return const PushHere(available: false);
    if (!_initialised) {
      _initialised = true;
      unawaited(
        platform.init(
          onTap: (tap) => unawaited(_onTap(tap)),
          onNewAddress: () => unawaited(_register(ask: false, force: true)),
        ),
      );
    }
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_register(ask: false)),
    );
    ref.onDispose(lifecycle.dispose);
    scheduleMicrotask(() => unawaited(_register(ask: false, force: true)));
    // On Android, notifications are asked for once, right after signing in,
    // with the system's own dialog: a feast's pushes need them before any
    // timer is started. A browser asks only from a tap.
    if (!kIsWeb) {
      scheduleMicrotask(
        () => unawaited(ref.read(timerPlatformProvider).askNotificationsOnce()),
      );
    }
    return PushHere(available: true, form: _form());
  }

  /// Turns on *Ring on this phone* where the device is not yet reachable (a
  /// browser asks for notifications here). True once it is registered.
  Future<bool> enable() => _register(ask: true, force: true);

  Future<bool> _register({required bool ask, bool force = false}) async {
    if (!ref.mounted || !state.available || _registering) return false;
    final last = _lastRegistered;
    final now = DateTime.now();
    if (!force && last != null && now.difference(last) < kPushRefreshEvery) {
      return true;
    }
    _registering = true;
    try {
      final platform = ref.read(pushPlatformProvider);
      final repo = ref.read(pushDeviceRepositoryProvider);
      final store = ref.read(pushDeviceIdStoreProvider);
      final address = await platform.address(ask: ask);
      if (address == null) return false;
      final id = await store.readOrCreate();
      await repo.register(
        id: id,
        address: address,
        form: _form(),
        timeZone: await platform.timeZone(),
      );
      _lastRegistered = now;
      if (ref.mounted) {
        state = PushHere(available: true, deviceId: id, form: state.form);
      }
      return true;
    } on Exception catch (e) {
      // Offline: the next resume tries again.
      debugPrint('push: not registered ($e)');
      return false;
    } finally {
      _registering = false;
    }
  }

  PushForm _form() {
    final view = PlatformDispatcher.instance.implicitView;
    final size = view == null
        ? null
        : view.physicalSize / view.devicePixelRatio;
    return pushFormFor(
      web: kIsWeb,
      touch: ref.read(pushPlatformProvider).touch,
      shortestSide: size?.shortestSide ?? 0,
    );
  }

  Future<void> _onTap(PushTap tap) async {
    if (!ref.mounted) return;
    if (!tap.isFeastTimer) {
      if (tap.route case final route?) _open(route);
      return;
    }
    final feastId = tap.feastId;
    final taskId = tap.taskId;
    if (feastId == null || taskId == null) return;
    final timers = ref.read(cookTimersProvider.notifier);
    final feasts = ref.read(feastRepositoryProvider);
    try {
      switch (tap.kind) {
        case PushActionKind.open:
          _open('/feasts/$feastId');
        case PushActionKind.stop:
          await stopPushedFeastTimer(
            timers: timers,
            feasts: feasts,
            now: ref.read(clockProvider)(),
            feastId: feastId,
            taskId: taskId,
          );
        case PushActionKind.addMinute:
          final signals = ref.read(feastSyncSignalsProvider);
          final added = await addPushedFeastMinute(
            feasts: feasts,
            now: ref.read(clockProvider)(),
            feastId: feastId,
            taskId: taskId,
            caughtUp: () => signals.catchUp(kPushedMinuteWait),
          );
          if (!added && ref.mounted) {
            await ref
                .read(timerPlatformProvider)
                .prompt(
                  key: 'feast-minute:$feastId:$taskId',
                  title: 'Couldn’t add a minute.',
                  body: 'Open the feast.',
                );
          }
      }
    } on Exception catch (e) {
      debugPrint('push: the timer was not changed ($e)');
    }
  }

  void _open(String route) {
    if (!route.startsWith('/')) return;
    final router = ref.read(routerProvider);
    if (router.state.uri.path == Uri.parse(route).path) return;
    unawaited(router.push<void>(route));
  }
}

/// A pushed timer's **Stop**: its job ticked, so it stops on every device,
/// and this device's own timer for it, if it holds one, stopped.
Future<void> stopPushedFeastTimer({
  required CookTimers timers,
  required FeastRepository feasts,
  required DateTime now,
  required String feastId,
  required String taskId,
}) async {
  timers.stop(feastTimerId(feastId, taskId));
  final live = await feasts.watchLive(feastId).first;
  if (live.isTicked(taskId)) return;
  await feasts.setTick(feastId, taskId, done: true, at: now);
}

/// Whether notifications may show on this device, read again each time the
/// app comes back (the cook may have just changed it in the settings).
@riverpod
Future<bool?> pushNotificationsAllowed(Ref ref) {
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.watch(pushPlatformProvider).notificationsAllowed();
}

/// How long a pushed **+1 min** waits for this device to catch up when the
/// feast or its plan is not here yet (a cold start from the notification).
const kPushedMinuteWait = Duration(seconds: 30);

/// A pushed timer's **+1 min**: the job's timer a minute longer everywhere
/// (a `feast_extension` row), so its end moves on every device, on the
/// timeline and in the server's ring. On a timer already over it is a whole
/// minute from now. This device then behaves like any other: a timer it
/// holds follows the plan, and the server pushes the new end.
///
/// A feast or plan missing here means *not here yet*: it waits for
/// [caughtUp] and reads again. False when they never came, so the press
/// was not kept; true otherwise, a job already ticked or gone included.
Future<bool> addPushedFeastMinute({
  required FeastRepository feasts,
  required DateTime now,
  required String feastId,
  required String taskId,
  Future<bool> Function()? caughtUp,
}) async {
  var feast = await feasts.watchFeast(feastId).first;
  var record = await feasts.loadPlan(feastId);
  if ((feast == null || record == null || !record.hasPlan) &&
      caughtUp != null &&
      await caughtUp()) {
    feast = await feasts.watchFeast(feastId).first;
    record = await feasts.loadPlan(feastId);
  }
  if (feast == null || record == null || !record.hasPlan) return false;
  final live = await feasts.watchLive(feastId).first;
  if (live.isTicked(taskId)) return true;
  final FeastPlan plan;
  try {
    plan = live.apply(FeastPlan.fromJson(record.plan));
  } on FormatException {
    return false;
  }
  final task = plan.tasks.where((t) => t.id == taskId).firstOrNull;
  if (task == null) return true;
  final day = feast.day;
  final end = DateTime(
    day.year,
    day.month,
    day.day,
  ).add(Duration(minutes: task.end));
  await feasts.extend(
    feastId,
    taskId,
    minutes: feastExtraMinutes(end: end, now: now),
    at: now,
  );
  return true;
}
