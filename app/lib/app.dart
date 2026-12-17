import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'core/money.dart';
import 'core/router/app_router.dart';
import 'core/sync/session.dart';
import 'core/theme/ansi_theme.dart';
import 'features/account/data/household_providers.dart';
import 'features/cook_plan/data/cook_plan_providers.dart';
import 'features/health/presentation/health_sync.dart';
import 'features/push/presentation/push_runner.dart';
import 'features/release/presentation/release_watch.dart';
import 'features/timers/presentation/timer_chrome.dart';
import 'shared/ansi_scroll.dart';
import 'shared/ansi_toast.dart';

/// Root widget. `MaterialApp.router` hosts go_router; every visible component
/// below it is Forui, wrapped once in [FTheme] with the Ansi theme.
class AnsiApp extends ConsumerWidget {
  const AnsiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps the session controller alive: it listens to auth changes and
    // connects/disconnects PowerSync.
    ref
      ..watch(sessionControllerProvider)
      // Keeps Health Connect in step with what was eaten, whatever is on
      // screen; it does nothing until the Account switch is on. Listened,
      // not watched: what it reports is Account's to show.
      ..listen(healthSyncRunnerProvider, (_, _) {})
      ..listen(pushRunnerProvider, (_, _) {})
      // On the web, notices a new release and reloads onto it.
      ..listen(releaseWatchProvider, (_, _) {})
      // Carries the last release's fridge rows over to cookings, once.
      ..listen(cookingCarryOverProvider, (_, _) {})
      // Keeps the household's Claude key status read, so a Claude door knows
      // at its first tap whether to open the how-to sheet instead.
      ..listen(claudeKeyProvider, (_, _) {});
    final theme = ansiThemeData();
    return MaterialApp.router(
      title: 'Ansi',
      debugShowCheckedModeBanner: false,
      theme: ansiHostTheme(),
      routerConfig: ref.watch(routerProvider),
      // One scrollbar for every list (`shared/ansi_scroll.dart`); the wide
      // panes' right gutter is measured against its thickness.
      scrollBehavior: const AnsiScrollBehavior(),
      // One [FToaster] for the whole app: `showRawFToast` walks up for it.
      builder: (context, child) => FTheme(
        data: theme,
        child: FToaster(
          // The anchor the zone handler toasts through: it runs outside the
          // widget tree and has no context of its own.
          child: KeyedSubtree(
            key: ansiToastAnchor,
            // On the web the tab's title counts the soonest timer down.
            child: TimerTabTitle(
              title: 'Ansi',
              child: _MoneyCurrencyScope(child: child!),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copies the household's currency into [moneyCurrency], the one place it is
/// set, and when it changes rebuilds everything below, so no screen (a pushed
/// page under the top one included) keeps a figure in the old sign.
class _MoneyCurrencyScope extends ConsumerWidget {
  const _MoneyCurrencyScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(householdCurrencyProvider);
    if (currency != moneyCurrency) {
      setMoneyCurrency(currency);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        void dirty(Element element) {
          element
            ..markNeedsBuild()
            ..visitChildren(dirty);
        }

        (context as Element).visitChildren(dirty);
      });
    }
    return child;
  }
}
