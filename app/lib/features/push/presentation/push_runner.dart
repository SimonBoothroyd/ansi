/// Push on this device: registering it while someone is signed in, and
/// answering a tap or a button on what the server pushed.
///
/// [PushRunner] registers this device with its person's home once a session
/// is ready, again on the way back to the app (at most hourly) and whenever
/// the push service hands it a new address. A phone registers by itself; a
/// browser only once *Ring on this phone* has been turned on there, as it
/// must ask for notifications from a tap.
///
/// A feast timer's buttons: what ends it (*It's out*) ticks its job and
/// **+1 min** makes its timer a minute longer; something due to go in has
/// *It's in*, which starts its timer. Each holds everywhere. A tap opens the
/// feast, or the push's `route`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/router/app_router.dart';
import '../../../core/sync/session.dart';
import '../../feast/data/feast_providers.dart';
import '../../feast/data/feast_taps.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../timers/data/timer_providers.dart';
import '../../timers/domain/cook_timer.dart';
import '../../timers/domain/timer_platform.dart';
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
    // A feast's own notifications answer here too, push or no push.
    ref.listen(feastTimerRequestProvider, fireImmediately: true, (_, asked) {
      final task = asked == null ? null : feastTaskOf(asked.timerId);
      if (asked == null || task == null) return;
      final kind = switch (asked.kind) {
        TimerActionKind.stop => PushActionKind.stop,
        TimerActionKind.addMinute => PushActionKind.addMinute,
        TimerActionKind.start => PushActionKind.start,
        TimerActionKind.open => PushActionKind.open,
      };
      scheduleMicrotask(() {
        if (!ref.mounted) return;
        ref.read(feastTimerRequestProvider.notifier).clear();
        unawaited(_onFeast(kind, task.feastId, task.taskId));
      });
    });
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
    if (!tap.isFeastTimer && !tap.isFeastStart) {
      if (tap.route case final route?) _open(route);
      return;
    }
    final feastId = tap.feastId;
    final taskId = tap.taskId;
    if (feastId == null || taskId == null) return;
    await _onFeast(tap.kind, feastId, taskId);
  }

  /// A button on a feast's notification, pushed or this device's own.
  Future<void> _onFeast(
    PushActionKind kind,
    String feastId,
    String taskId,
  ) async {
    final feasts = ref.read(feastRepositoryProvider);
    final now = ref.read(clockProvider)();
    Future<bool> caughtUp() =>
        ref.read(feastSyncSignalsProvider).catchUp(kPushedTapWait);
    try {
      final (kept, failed) = switch (kind) {
        PushActionKind.open => (true, ''),
        PushActionKind.stop => (
          await endFeastTimer(
            feasts: feasts,
            now: now,
            feastId: feastId,
            taskId: taskId,
            caughtUp: caughtUp,
          ),
          'Couldn’t say that’s done.',
        ),
        PushActionKind.start => (
          await startFeastStep(
            feasts: feasts,
            now: now,
            feastId: feastId,
            taskId: taskId,
            caughtUp: caughtUp,
          ),
          'Couldn’t start that timer.',
        ),
        PushActionKind.addMinute => (
          await extendFeastTimer(
            feasts: feasts,
            now: now,
            feastId: feastId,
            taskId: taskId,
            caughtUp: caughtUp,
          ),
          'Couldn’t add a minute.',
        ),
      };
      if (!ref.mounted) return;
      if (kind == PushActionKind.open) return _open('/feasts/$feastId');
      if (!kept) return await _say(failed, feastId, taskId);
      // Kept first: this device's own timer going is then no news.
      if (kind == PushActionKind.stop) {
        ref
            .read(cookTimersProvider.notifier)
            .stop(feastTimerId(feastId, taskId));
      }
    } on Exception catch (e) {
      debugPrint('push: the timer was not changed ($e)');
    }
  }

  /// The tap was not kept: the feast never came to this device.
  Future<void> _say(String failed, String feastId, String taskId) => ref
      .read(timerPlatformProvider)
      .prompt(
        key: 'tap:$feastId:$taskId',
        title: failed,
        body: 'Open the feast.',
      );

  void _open(String route) {
    if (!route.startsWith('/')) return;
    final router = ref.read(routerProvider);
    if (router.state.uri.path == Uri.parse(route).path) return;
    unawaited(router.push<void>(route));
  }
}

/// Whether notifications may show on this device, read again each time the
/// app comes back (the cook may have just changed it in the settings).
@riverpod
Future<bool?> pushNotificationsAllowed(Ref ref) {
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.watch(pushPlatformProvider).notificationsAllowed();
}

/// How long a tap on a push waits for this device to catch up when the feast
/// or its plan is not here yet (a cold start from the notification).
const kPushedTapWait = Duration(seconds: 30);
