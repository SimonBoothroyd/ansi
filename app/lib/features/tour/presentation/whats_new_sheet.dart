/// What's new: one release's note as a sheet, one row per bullet, and the
/// release tour behind *Take the tour*.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_tour.dart';
import '../data/tour_seen_store.dart';
import '../domain/release_notes.dart';
import 'tour_steps.dart';

/// Shows [note] once: it is recorded seen as the sheet opens, with every
/// older note. *Take the tour* closes the sheet and walks the note's stops;
/// *Got it*, the barrier and a drag down only close it.
Future<void> showWhatsNew(
  BuildContext context,
  ReleaseNote note, {
  required ProviderContainer container,
}) async {
  await container
      .read(tourSeenStoreProvider)
      .markNotes(seenByShowing(releaseNotes, note));
  if (!context.mounted) return;
  final take = await showAnsiSheet<bool>(
    context: context,
    builder: (_) => WhatsNewSheet(note: note),
  );
  if (take ?? false) {
    container.read(ansiTourProvider.notifier).start(stepsOf(note.tour));
  }
}

class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet({required this.note, super.key});

  final ReleaseNote note;

  @override
  Widget build(BuildContext context) {
    final tour = note.tourButton;
    return AnsiSheetShell(
      dismiss: AnsiSheetDismiss.none,
      topPadding: 20,
      scrollable: true,
      children: [
        Text(
          note.kicker.toUpperCase(),
          style: ansiLabel(color: AnsiColors.herb),
        ),
        const SizedBox(height: 6),
        Text(
          note.title,
          style: ansiSerif(size: AnsiType.title, weight: FontWeight.w500),
        ),
        const SizedBox(height: 16),
        for (final bullet in note.bullets) _BulletRow(bullet: bullet),
        const SizedBox(height: 6),
        if (tour != null) ...[
          FButton(
            onPress: () => Navigator.of(context).pop(true),
            child: Text(tour),
          ),
          const SizedBox(height: 4),
        ],
        FButton(
          variant: tour == null ? FButtonVariant.primary : FButtonVariant.ghost,
          onPress: () => Navigator.of(context).pop(false),
          child: const Text(kNoteGotIt),
        ),
      ],
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({required this.bullet});

  final NoteBullet bullet;

  static const _glyphs = {
    NoteMark.users: FLucideIcons.users,
    NoteMark.house: FLucideIcons.house,
    NoteMark.mapPin: FLucideIcons.mapPin,
    NoteMark.key: FLucideIcons.keyRound,
    NoteMark.utensils: FLucideIcons.utensils,
    NoteMark.sparkles: FLucideIcons.sparkles,
    NoteMark.listChecks: FLucideIcons.listChecks,
    NoteMark.chefHat: FLucideIcons.chefHat,
  };

  @override
  Widget build(BuildContext context) {
    final onTour = bullet.onTheTour;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              // A bullet with a stop is herb; one without reads quieter.
              color: onTour ? AnsiColors.herbSoft : AnsiColors.paper,
              border: onTour ? null : Border.all(color: AnsiColors.line),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _glyphs[bullet.mark],
              size: 17,
              color: onTour ? AnsiColors.herbDeep : AnsiColors.muted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: bullet.title,
                    children: [
                      if (onTour) ...[
                        const TextSpan(text: '  '),
                        TextSpan(
                          // Joined by no-break spaces: a title too long for
                          // the line takes the whole tag to the next one.
                          text: kNoteOnTheTour.toUpperCase().replaceAll(
                            ' ',
                            '\u00A0',
                          ),
                          style: ansiMono(
                            size: 9,
                            color: AnsiColors.herb,
                            weight: FontWeight.w500,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ],
                  ),
                  style: ansiSans(size: 14.5, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  tourLine(bullet.line),
                  style: ansiSans(size: 13.5, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
