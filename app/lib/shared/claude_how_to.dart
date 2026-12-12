/// How a household gets its own Claude key: one widget, the only place its
/// words are written, shown in two places.
///
/// - Account → Claude embeds [ClaudeHowTo] beside the paste field.
/// - A Claude door (recipe import, receipt scan, label read, Ask) opened when
///   the household has no key shows it as a sheet, [showClaudeHowToSheet],
///   ending in a way to Account → Claude. [openClaudeDoor] is that door.
///
/// `docs/design-docs/households-and-homes.md` §6.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../core/theme/ansi_theme.dart';
import '../core/theme/ansi_tokens.dart';
import '../features/account/data/household_providers.dart';
import '../features/account/presentation/claude_view.dart';
import 'ansi_modals.dart';
import 'ansi_sheet_shell.dart';
import 'guarded_navigation.dart';
import 'write.dart';

/// Where keys are made.
final Uri kAnthropicKeysUrl = Uri.parse(
  'https://console.anthropic.com/settings/keys',
);

/// What the key is for, how to get one, and how to keep its spending
/// bounded.
class ClaudeHowTo extends StatelessWidget {
  const ClaudeHowTo({super.key});

  static const _steps = [
    'Sign in at console.anthropic.com.',
    'Make a workspace for Ansi and give it a monthly spend limit.',
    'In that workspace, open API keys and create a key named Ansi.',
    'Paste it into Ansi under Account, then Claude.',
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Recipe import, receipts, labels and Ask run on Claude. Your '
        'household brings its own Anthropic key and pays for what it uses.',
        style: ansiSans(size: 14),
      ),
      const SizedBox(height: 12),
      for (final (i, step) in _steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '${i + 1}',
                  style: ansiMono(size: 13, color: AnsiColors.herbDeep),
                ),
              ),
              Expanded(child: Text(step, style: ansiSans(size: 14))),
            ],
          ),
        ),
      const SizedBox(height: 6),
      Text(
        'A key of its own, with its own limit, keeps what Ansi can spend '
        'apart from anything else on your account.',
        style: ansiSans(size: 13, color: AnsiColors.muted),
      ),
      const SizedBox(height: 12),
      FButton(
        variant: FButtonVariant.outline,
        prefix: const Icon(FLucideIcons.externalLink),
        onPress: () => unawaited(
          launchUrl(kAnthropicKeysUrl, mode: LaunchMode.externalApplication),
        ),
        child: const Text('Open the console'),
      ),
    ],
  );
}

/// The how-to as a sheet, ending in *Set up in Account*.
Future<void> showClaudeHowToSheet(BuildContext context) {
  final host = hostContextOf(context);
  return showAnsiSheet<void>(
    context: context,
    builder: (sheetContext) => AnsiSheetShell(
      title: 'Claude needs a key',
      centerTitle: false,
      scrollable: true,
      children: [
        const SizedBox(height: 8),
        const ClaudeHowTo(),
        const SizedBox(height: 10),
        FButton(
          onPress: () {
            Navigator.of(sheetContext).pop();
            host.context.pushOnce(kClaudeRoute);
          },
          child: const Text('Set up in Account'),
        ),
      ],
    ),
  );
}

/// A Claude door: runs [open] unless the household is known to have no key,
/// when it opens the how-to sheet instead.
///
/// Before the household's row has synced the key is unknown, and the door
/// opens: the function then answers for itself.
void openClaudeDoor(BuildContext context, VoidCallback open) {
  if (_knownKeyless(context)) {
    unawaited(showClaudeHowToSheet(context));
    return;
  }
  open();
}

bool _knownKeyless(BuildContext context) {
  try {
    final key = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(claudeKeyProvider);
    return key != null && !key.isSet;
  } on Object {
    // No session or no database: nothing is known, so the door opens.
    return false;
  }
}
