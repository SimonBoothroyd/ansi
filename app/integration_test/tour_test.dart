/// Sim smoke — TOUR: the welcome tour on a fresh install, walked stop by
/// stop with Next to Done; then a second launch, which shows nothing, and
/// the Account row that replays it, skipped.
///
/// Every other file launches with the tour marked seen
/// (`SmokeStack.pumpApp`), so this is the one place the overlay meets the
/// real shell, the real anchors and a household on the real stack. The
/// household is the usual two people in one home, so the tour is five stops
/// and the Shop is empty: stop 5's toggle is not drawn and its card shows
/// centred, which is the missing-anchor path on a device.
///
/// Local gate `make test-sim FILE=tour`; CI runs it only on demand
/// (`sim.yml`). Needs the local backend running (`make db-up`) and the usual
/// `--dart-define`s.
library;

import 'package:ansi/features/tour/data/tour_seen_store.dart';
import 'package:ansi/shared/ansi_tour.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:integration_test/integration_test.dart';

import 'support/drive.dart';
import 'support/stack.dart';

/// The welcome tour's five stops for a one-home household, and the button
/// each one ends with.
const _stops = [
  ('Your recipes', 'Next'),
  ('Put a meal on a day', 'Next'),
  ('What to cook, and how much', 'Next'),
  ('One list for the week', 'Next'),
  ('Count what’s in the cupboard', 'Done'),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SmokeStack stack;

  setUpAll(() async => stack = await SmokeStack.start());
  tearDownAll(() => stack.dispose());

  testWidgets('tour: a fresh install is asked, and walks the welcome', (
    tester,
  ) async {
    ignoreForuiSemanticsAssertion();
    await stack.openLibrary(tester, tour: TourStart.fresh);

    await pumpUntilFound(tester, find.text('A quick look round?'));
    expect(find.text('5 stops. Replay any time from Account.'), findsOneWidget);
    await tester.tap(find.text('Show me'));

    for (final (title, button) in _stops) {
      await pumpUntilFound(tester, find.text(title));
      await tester.tap(find.text(button));
    }
    await pumpUntilGone(tester, find.byType(TourCardView));

    final seen = await TourSeenStore().read();
    expect(seen.welcome, isTrue, reason: 'Done records the welcome as had');
    expect(seen.notes, isNotEmpty, reason: 'and every note with it');
  });

  testWidgets('tour: a second launch shows nothing; Account replays it', (
    tester,
  ) async {
    ignoreForuiSemanticsAssertion();
    await stack.openLibrary(tester, tour: TourStart.kept);

    // Past the launcher's look for an idle shell, several times over.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TourCardView), findsNothing);
    expect(find.text('Homes'), findsNothing, reason: 'no note either');

    await tester.tap(find.byIcon(FLucideIcons.users).first);
    await pumpUntilFound(tester, find.text('Account'));
    await scrollTo(tester, find.text('Replay the welcome tour'));
    await tester.tap(find.text('Replay the welcome tour'));

    // The replay starts at the first stop: the person already said yes.
    await pumpUntilFound(tester, find.text('Your recipes'));
    expect(find.text('A quick look round?'), findsNothing);
    await tester.tap(find.text('Skip tour'));
    await pumpUntilGone(tester, find.byType(TourCardView));
    expect(find.text('Our Cookbook'), findsOneWidget);
  });
}
