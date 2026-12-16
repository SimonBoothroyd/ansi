/// Push on this device: registering it while someone is signed in, and
/// answering a tap or a button on what the server pushed.
///
/// [PushRunner] registers this device with its person's home once a session
/// is ready, again on the way back to the app (at most hourly) and whenever
/// the push service hands it a new address. A phone registers by itself; a
/// browser only once *Ring on this phone* has been turned on there, as it
/// must ask for notifications from a tap.
///
/// A feast timer's buttons: **Stop** ticks its job, so it stops on every
/// device; **+1 min** gives this device one more minute (the timer it holds,
/// or a fresh one-minute timer when it holds none). A tap opens the feast,
/// or the push's `route`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/router/app_router.dart';
import '../../../core/sync/session.dart';
import '../../feast/data/feast_providers.dart';
import '../../feast/domain/feast_plan.dart';
import '../../feast/domain/feast_repository.dart';
import '../../feast/domain/feast_setup.dart';
import '../../feast/domain/feast_timeline.dart';
import '../../feast/presentation/feast_on_the_day.dart';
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
  });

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
    return const PushHere(available: true);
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
      if (ref.mounted) state = PushHere(available: true, deviceId: id);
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
          final started = await addPushedFeastMinute(
            timers: timers,
            held: ref.read(cookTimersProvider),
            feasts: feasts,
            feastId: feastId,
            taskId: taskId,
          );
          if (started && ref.mounted) ref.read(feastOnTheDayProvider(feastId));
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

/// A pushed timer's **+1 min**: one more minute on this device. The timer it
/// holds gets the minute; holding none, it starts a one-minute timer for the
/// job. True when it started one, so the caller arms the feast here and
/// stopping that timer ticks the job.
Future<bool> addPushedFeastMinute({
  required CookTimers timers,
  required CookTimersState held,
  required FeastRepository feasts,
  required String feastId,
  required String taskId,
}) async {
  final id = feastTimerId(feastId, taskId);
  if (held[id] != null) {
    timers.adjust(id, kTimerNudge);
    return false;
  }
  final record = await feasts.loadPlan(feastId);
  if (record == null || !record.hasPlan) return false;
  final FeastPlan plan;
  final FeastTimeline timeline;
  try {
    plan = FeastPlan.fromJson(record.plan);
    timeline = FeastTimeline.of(FeastSetup.fromJson(record.setup), plan);
  } on FormatException {
    return false;
  }
  final task = plan.tasks.where((t) => t.id == taskId).firstOrNull;
  if (task == null) return false;
  timers.startFeast(
    feast: CookTimerFeast(
      feastId: feastId,
      taskId: taskId,
      label: task.label,
      letter: timeline.letterOf(task.dish),
    ),
    recipeId: task.dish,
    dishTitle: timeline.dishTitle(task.dish),
    total: kTimerNudge,
    left: kTimerNudge,
  );
  return true;
}
