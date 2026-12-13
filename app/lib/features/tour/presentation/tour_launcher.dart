/// Shows, once per launch at most, the one thing this phone has not seen: the
/// welcome tour on the first shell after a sign-in, else the newest release
/// note's sheet.
///
/// It waits for the shell to be idle: a tab root on screen, nothing pushed
/// over it and no sheet or dialog open, no tour running, the session ready.
/// So it never opens over a sheet, a dialog, the connecting view or a
/// deep-linked page; a phone opened on a shared recipe gets its turn once the
/// person is back on a tab.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../../core/sync/session.dart';
import '../../../shared/ansi_side_nav.dart' show ansiBranchLocations;
import '../../../shared/ansi_tour.dart';
import '../../../shared/guarded_navigation.dart';
import '../data/tour_seen_store.dart';
import '../domain/release_notes.dart';
import '../domain/tour.dart';
import 'tour_steps.dart';
import 'whats_new_sheet.dart';

/// How often the launcher looks for an idle shell; also how long the first
/// screen has to draw before anything covers it.
const kTourIdlePoll = Duration(milliseconds: 600);

class TourLauncher extends StatefulWidget {
  const TourLauncher({required this.child, super.key});

  final Widget child;

  @override
  State<TourLauncher> createState() => _TourLauncherState();
}

class _TourLauncherState extends State<TourLauncher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_launch());
    });
  }

  Future<void> _launch() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final seen = await container.read(tourSeenStoreProvider).read();
    final launch = launchFor(seen, releaseNotes);
    if (launch is LaunchNothing) return;
    // Sized before the wait, so the idle check is the last thing before it
    // shows.
    final welcome = launch is LaunchWelcome
        ? await welcomeSteps(container, asking: true)
        : null;
    do {
      await Future<void>.delayed(kTourIdlePoll);
      if (!mounted) return;
    } while (!_idle(container));
    if (!mounted) return;
    switch (launch) {
      case LaunchWelcome():
        startWelcomeTour(container, welcome!);
      case LaunchNote(:final note):
        await showWhatsNew(context, note, container: container);
      case LaunchNothing():
        return;
    }
  }

  bool _idle(ProviderContainer container) {
    final path = context.topLocationPath;
    if (path == null || !ansiBranchLocations.contains(path)) return false;
    // A pushed page, a sheet or a dialog: all are routes on the shell
    // navigator, over the tab shell.
    if (ansiShellNavigatorKey.currentState?.canPop() ?? true) return false;
    if (container.read(ansiTourProvider) != null) return false;
    return container.read(sessionControllerProvider) is SessionReady;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
