/// `/account`: the household's homes as cards, the one lived in open with its
/// week, money and kitchen; *Every home*, what the household shares (its
/// Claude key, each person's usual portion); *This phone*, on Android only
/// (Health Connect); and a foot with no heading: the welcome tour, Sign out,
/// and the sync line, a row of its own only when something is wrong. A pushed
/// page, not a fifth tab. Two columns once the chrome is beside it.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/sync/session.dart';
import '../../../core/sync/sync_health.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_layout.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/sync_health_row.dart';
import '../../../shared/sync_words.dart';
import '../../health/data/health_providers.dart';
import '../../health/presentation/health_section.dart';
import '../../planning/presentation/household_section.dart';
import '../../tour/presentation/replay_tour_row.dart';
import '../data/household_providers.dart';
import '../domain/claude_key_repository.dart';
import 'claude_view.dart';
import 'households_section.dart';

/// The route the Library header's household control opens.
const kAccountRoute = '/account';

class AccountView extends ConsumerWidget {
  const AccountView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = AnsiLayout.of(context) == AnsiLayout.expanded;
    // Android only; nothing elsewhere.
    final thisPhone = ref.watch(healthIsSupportedProvider);
    const gap = SizedBox(height: 28);

    final homes = HouseholdHomesSection(
      here: const ThisHomeSettings(),
      wide: wide,
    );
    final rest = <Widget>[
      if (thisPhone) ...[const _ThisPhone(), gap],
      const _Foot(),
    ];

    return FScaffold(
      // The shell is not above a pushed page, so this scaffold keeps its own
      // inset handling.
      header: FHeader.nested(
        title: Text('Account', style: ansiHeaderTitle()),
        // Both doors push this page; a pasted `/#/account` has nothing under
        // it and lands on the Library.
        prefixes: [FHeaderAction.back(onPress: () => ansiBack(context))],
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          homes,
          gap,
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(child: _EveryHome()),
                const SizedBox(width: 28),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: rest,
                  ),
                ),
              ],
            )
          else ...[
            const _EveryHome(),
            gap,
            ...rest,
          ],
        ],
      ),
    );
  }
}

/// What the household shares, the same on every phone: its Claude key, and
/// each person's usual portion.
class _EveryHome extends StatelessWidget {
  const _EveryHome();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AnsiMicroLabel('Every home', color: AnsiColors.herb, gap: 10),
      _ClaudeRow(),
      SizedBox(height: 16),
      AnsiMicroLabel('Usual portions', gap: 6),
      UsualPortions(),
    ],
  );
}

/// This phone's own setting: Health Connect, on Android.
class _ThisPhone extends StatelessWidget {
  const _ThisPhone();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AnsiMicroLabel('This phone', color: AnsiColors.herb, gap: 10),
      HealthSection(),
    ],
  );
}

/// The two acts with nothing to set, and the sync line under them. Waiting,
/// stuck or refused, the line becomes the group's first row, with its own
/// act; a stall or a refused write still raises the shell's banner
/// everywhere.
class _Foot extends ConsumerWidget {
  const _Foot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(syncHealthProvider).asData?.value;
    final settled = health is SyncSettled;
    final line = settled ? syncLine(health, now: DateTime.now()).text : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FItemGroup(
          children: [
            if (!settled) const SyncHealthRow(),
            const ReplayTourRow(),
            FItem(
              prefix: const Icon(FLucideIcons.logOut),
              title: const Text('Sign out'),
              onPress: () async {
                // The page can unmount under the dialog, so read the
                // notifier through the container captured before the await.
                final container = ProviderScope.containerOf(
                  context,
                  listen: false,
                );
                if (await confirmSignOut(context)) {
                  await container
                      .read(sessionControllerProvider.notifier)
                      .signOut();
                }
              },
            ),
          ],
        ),
        if (line != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              line,
              key: const ValueKey('sync-line'),
              textAlign: TextAlign.center,
              style: ansiMono(size: 11, color: AnsiColors.muted),
            ),
          ),
      ],
    );
  }
}

/// The household's Claude key: its status, and the way to its screen.
class _ClaudeRow extends ConsumerWidget {
  const _ClaudeRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(claudeKeyProvider) ?? ClaudeKey.none;
    return FItemGroup(
      children: [
        FItem(
          key: const ValueKey('claude-row'),
          prefix: const Icon(FLucideIcons.sparkles),
          title: const Text('Claude key'),
          subtitle: Text(
            key.status,
            style: ansiMono(size: 12, color: claudeStatusColor(key)),
          ),
          suffix: const Icon(FLucideIcons.chevronRight),
          onPress: () => context.pushOnce(kClaudeRoute),
        ),
      ],
    );
  }
}

/// Asks before signing out: sign-out disconnects sync and clears this device's
/// local copy of the household data (it stays on the server).
Future<bool> confirmSignOut(BuildContext context) async {
  return askAnsi(
    context,
    title: 'Sign out?',
    body: 'Your data comes back when you sign in.',
    confirm: 'Sign out',
  );
}
