/// The web app noticing a new release (`../domain/release.dart` says why).
///
/// [ReleaseWatch] asks which release is live when the tab comes back to the
/// front, every [kReleaseCheckEvery] while it is in front, and when the
/// server refuses a write. Back in front at a safe moment, it reloads; any
/// other time it shows the strip ([ReleaseNotice]), drawn by the sync banner,
/// and the strip's *Reload* waits for a safe moment. Never on a cold start:
/// a tab that has just loaded runs whatever is live.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/router/app_router.dart';
import '../../../core/sync/dropped_write.dart';
import '../../../shared/write.dart';
import '../../timers/data/timer_providers.dart';
import '../data/browser_release_host.dart'
    if (dart.library.js_interop) '../data/browser_release_host_web.dart';
import '../domain/release.dart';

part 'release_watch.g.dart';

/// The release this build was cut from, compiled in (`ANSI_RELEASE`). Blank
/// in a local build, which never checks.
@Riverpod(keepAlive: true)
String runningRelease(Ref ref) => Env.release;

@Riverpod(keepAlive: true)
ReleaseHost releaseHost(Ref ref) => const BrowserReleaseHost();

/// Whether a reload right now loses nothing ([releaseMomentSafe]).
@Riverpod(keepAlive: true)
bool Function() releaseSafeMoment(Ref ref) => () {
  final router = ref.read(routerProvider);
  final focused = FocusManager.instance.primaryFocus?.context;
  return releaseMomentSafe(
    path: router.state.uri.path,
    // A sheet, a dialog or a pushed page sits on one of the two navigators.
    overlaid:
        (ansiShellNavigatorKey.currentState?.canPop() ?? false) ||
        (router.routerDelegate.navigatorKey.currentState?.canPop() ?? false),
    writing: guardedWritesInFlight,
    ringing: ref.read(cookTimersProvider).due.isNotEmpty,
    typing:
        focused != null &&
        focused.findAncestorWidgetOfExactType<EditableText>() != null,
  );
};

/// What the strip says: nothing, or the release that is live.
@immutable
class ReleaseNotice {
  const ReleaseNotice({this.live, this.waiting = false});

  static const none = ReleaseNotice();

  /// The live release, when it is not this build's.
  final String? live;

  /// *Reload* was tapped and waits for a safe moment.
  final bool waiting;

  /// A new Ansi is ready.
  bool get outdated => live != null;
}

@Riverpod(keepAlive: true)
class ReleaseWatch extends _$ReleaseWatch {
  /// How often a waiting *Reload* looks again for a safe moment.
  static const waitStep = Duration(seconds: 1);

  bool _checking = false;
  Timer? _waiting;

  @override
  ReleaseNotice build() {
    final host = ref.watch(releaseHostProvider);
    if (!host.available || ref.watch(runningReleaseProvider).isEmpty) {
      return ReleaseNotice.none;
    }
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(check(ReleaseCheck.returned)),
    );
    final timer = Timer.periodic(kReleaseCheckEvery, (_) {
      final now = WidgetsBinding.instance.lifecycleState;
      if (now == AppLifecycleState.resumed) {
        unawaited(check(ReleaseCheck.timer));
      }
    });
    ref
      ..onDispose(lifecycle.dispose)
      ..onDispose(timer.cancel)
      ..onDispose(() => _waiting?.cancel())
      // A refusal is the surest sign this build is old.
      ..listen(droppedWritesProvider, (before, after) {
        if (after.length > (before?.length ?? 0)) {
          unawaited(check(ReleaseCheck.refusal));
        }
      });
    return ReleaseNotice.none;
  }

  /// Asks which release is live and does what [releaseMove] says. A failed
  /// read changes nothing.
  Future<void> check(ReleaseCheck why) async {
    if (_checking) return;
    _checking = true;
    try {
      final host = ref.read(releaseHostProvider);
      final live = await host.liveRelease();
      if (!ref.mounted || live == null) return;
      final move = releaseMove(
        running: ref.read(runningReleaseProvider),
        live: live,
        why: why,
        safe:
            why == ReleaseCheck.returned &&
            ref.read(releaseSafeMomentProvider)(),
        reloadedFor: host.reloadedFor,
      );
      switch (move) {
        case ReleaseMove.none:
          _waiting?.cancel();
          state = ReleaseNotice.none;
        case ReleaseMove.reload:
          host.reloadFor(live);
        case ReleaseMove.strip:
          state = ReleaseNotice(live: live, waiting: state.waiting);
      }
    } finally {
      _checking = false;
    }
  }

  /// The strip's *Reload*: at once when nothing would be lost, otherwise as
  /// soon as nothing would.
  void reloadWhenSafe() {
    final live = state.live;
    if (live == null) return;
    _waiting?.cancel();
    if (ref.read(releaseSafeMomentProvider)()) {
      ref.read(releaseHostProvider).reloadFor(live);
      return;
    }
    state = ReleaseNotice(live: live, waiting: true);
    _waiting = Timer(waitStep, reloadWhenSafe);
  }
}
