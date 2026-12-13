/// `/account`: the household and its homes, its Claude key, the home this
/// phone shows, this device's sync health and its welcome tour, and the
/// session. A pushed page,
/// not a fifth tab.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/sync/session.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/sync_health_row.dart';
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
          // Online-only: the homes, and the household's doors on its header.
          const HouseholdHomesSection(),
          const SizedBox(height: 26),

          const _Eyebrow('Claude'),
          const _ClaudeRow(),
          const SizedBox(height: 26),

          const _Eyebrow('This home'),
          const HouseholdSection(),
          const SizedBox(height: 26),

          // The quiet half of sync health. A stall or a refused write still
          // raises the shell's banner everywhere.
          const _Eyebrow('This device'),
          FItemGroup(children: const [SyncHealthRow(), ReplayTourRow()]),
          const SizedBox(height: 26),

          // Android only; draws nothing elsewhere.
          if (ref.watch(healthIsSupportedProvider)) ...[
            const _Eyebrow('Health Connect'),
            const HealthSection(),
            const SizedBox(height: 26),
          ],

          const _Eyebrow('Session'),
          FItemGroup(
            children: [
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
        ],
      ),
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

/// A section heading in herb caps.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text.toUpperCase(), style: ansiLabel(color: AnsiColors.herb)),
  );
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
