/// The tours as the engine draws them: domain cards turned into
/// [AnsiTourStep]s, and the welcome tour sized to the household.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/sync/session.dart';
import '../../../shared/ansi_tour.dart';
import '../../account/data/household_providers.dart';
import '../data/tour_seen_store.dart';
import '../domain/release_notes.dart';
import '../domain/tour.dart';

/// How long the welcome tour waits for the server's count of homes before it
/// goes ahead with four stops.
const kHomesWait = Duration(seconds: 3);

/// [line] as spans, with each [kUsersGlyph] drawn as the Lucide users glyph.
InlineSpan tourLine(String line) {
  final parts = line.split(kUsersGlyph);
  return TextSpan(
    children: [
      for (final (i, part) in parts.indexed) ...[
        if (i > 0)
          const WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(FLucideIcons.users, size: 14),
          ),
        TextSpan(text: part),
      ],
    ],
  );
}

AnsiTourStep stepOf(TourCard card) => AnsiTourStep(
  kicker: card.kicker,
  title: card.title,
  line: tourLine(card.line),
  skip: card.skip,
  next: card.next,
  anchor: card.anchor,
  route: card.route,
  progress: card.progress,
);

List<AnsiTourStep> stepsOf(Iterable<TourCard> cards) => [
  for (final card in cards) stepOf(card),
];

/// The welcome tour for this household: five stops when it has two homes or
/// more, else four. Offline, or slower than [kHomesWait], it is four.
///
/// [asking] false leaves out the card that asks, for a replay.
Future<List<AnsiTourStep>> welcomeSteps(
  ProviderContainer container, {
  required bool asking,
}) async {
  final session = container.read(sessionControllerProvider);
  final here = session is SessionReady ? session.session.householdId : null;
  var homes = 1;
  String? home;
  try {
    final household = await container
        .read(householdsRepositoryProvider)
        .household()
        .timeout(kHomesWait);
    homes = household.homes.length;
    home = household.homes.where((h) => h.id == here).firstOrNull?.name;
  } on Exception {
    // The count is a nicety: without it the tour is the four stops every
    // household has.
  }
  return stepsOf(welcomeTour(homes: homes, home: home, asking: asking));
}

/// Starts the welcome tour; its end, finished or skipped, records it seen
/// along with every release note.
void startWelcomeTour(ProviderContainer container, List<AnsiTourStep> steps) {
  container
      .read(ansiTourProvider.notifier)
      .start(
        steps,
        onEnd: ({required finished}) =>
            unawaited(container.read(tourSeenStoreProvider).markWelcome()),
      );
}

/// Runs the welcome tour again from its first stop: the Account row.
Future<void> replayWelcomeTour(ProviderContainer container) async {
  startWelcomeTour(container, await welcomeSteps(container, asking: false));
}
