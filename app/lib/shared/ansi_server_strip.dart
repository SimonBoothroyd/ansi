/// The strip under a header wherever a live server read is on screen, and
/// only there: grey while the live updates are down but the last read is
/// fresh (taps still send), amber once a read has failed (the screen greys
/// and nothing sends). Nothing at all while connected. The wording is the
/// caller's.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/theme/ansi_theme.dart';
import '../core/theme/ansi_tokens.dart';

/// How the strip reads.
enum AnsiServerStripTone {
  /// Reconnecting: the screen stands as it is.
  grey,

  /// Offline: the screen is as of the time it names.
  amber,
}

class AnsiServerStrip extends StatelessWidget {
  const AnsiServerStrip({required this.tone, required this.text, super.key});

  final AnsiServerStripTone tone;
  final String text;

  @override
  Widget build(BuildContext context) {
    final amber = tone == AnsiServerStripTone.amber;
    final ink = amber ? AnsiColors.cautionInk : AnsiColors.muted;
    return Container(
      key: ValueKey('server-strip-${tone.name}'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
      decoration: BoxDecoration(
        color: amber ? AnsiColors.caution : AnsiColors.paper,
        border: Border(
          bottom: BorderSide(
            color: amber ? AnsiColors.cautionLine : AnsiColors.line,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            amber ? FLucideIcons.cloudOff : FLucideIcons.refreshCw,
            size: 13,
            color: ink,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: ansiMono(size: 11, color: ink)),
          ),
        ],
      ),
    );
  }
}
