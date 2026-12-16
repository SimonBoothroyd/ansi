/// `/account` (plan 0071): the homes as cards, *Every home* (the Claude key
/// and the usual portions), *This phone* on Android only, and the foot — the
/// tour, Sign out, and the sync line, a row only when something is wrong. Two
/// columns once the window is wide.
library;

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/sync/sync_health.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/claude_key_repository.dart';
import 'package:ansi/features/account/presentation/account_view.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/health/data/health_providers.dart';
import 'package:ansi/features/planning/data/planning_providers.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/shared/tour_anchor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/fake_planning_repository.dart';

const _roster = [
  Member(id: 'm1', displayName: 'Ada'),
  Member(id: 'm2', displayName: 'Jun', portionFactor: 0.75),
];

/// Flutter's tests run as Android, so the Health Connect section would draw
/// and reach for the platform; its own test file covers it.
final _noHealthConnect = healthIsSupportedProvider.overrideWithValue(false);

/// A signed-in phone in one home. Account sits behind the auth gate.
class _ReadySession extends SessionController {
  @override
  SessionState build() => const SessionReady((userId: 'u1', householdId: 'h1'));
}

final _signedIn = sessionControllerProvider.overrideWith(_ReadySession.new);

/// The home this phone shows, from its own copy, and its kitchen unset.
final _thisHome = <Override>[
  homeNameProvider.overrideWith((ref) => Stream.value('Lisbon')),
  homeKitchenProvider.overrideWith((ref) => Stream.value(null)),
];

SyncHealth _settled() => SyncSettled(DateTime.now());

Widget _host(List<Override> overrides, {SyncHealth? health}) {
  final sync = health ?? _settled();
  final all = <Override>[
    _noHealthConnect,
    _signedIn,
    ..._thisHome,
    syncHealthProvider.overrideWith((ref) => Stream.value(sync)),
    planningRepositoryProvider.overrideWithValue(
      FakePlanningRepository(_roster),
    ),
    ...overrides,
  ];
  return ProviderScope(
    overrides: all,
    child: MaterialApp(
      home: const AccountView(),
      builder: (context, child) => FTheme(
        data: ansiThemeData(),
        child: FToaster(child: child!),
      ),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  List<Override> overrides = const [],
  SyncHealth? health,
}) async {
  await tester.pumpWidget(_host(overrides, health: health));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the page: your homes, every home, and the foot', (tester) async {
    await _pump(tester);

    expect(find.text('Account'), findsOneWidget);
    expect(find.text('YOUR HOMES'), findsOneWidget);
    expect(find.text('Lisbon'), findsOneWidget, reason: 'the open card');
    expect(find.text('WEEK'), findsOneWidget);
    expect(find.text('Money in'), findsOneWidget);
    expect(find.text('Kitchen'), findsOneWidget);
    await _scrollTo(tester, find.text('Sign out'));
    expect(find.text('EVERY HOME'), findsOneWidget);
    expect(find.text('USUAL PORTIONS'), findsOneWidget);
    expect(find.text('Replay the welcome tour'), findsOneWidget);
    // Off Android there is no phone setting, so no heading for one.
    expect(find.text('THIS PHONE'), findsNothing);
    // The old headings are gone.
    for (final gone in ['HOUSEHOLD', 'THIS HOME', 'THIS DEVICE', 'SESSION']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
  });

  testWidgets("the Kitchen row is the tour's account.kitchen, offline too", (
    tester,
  ) async {
    // No household from the server: the open card is this phone's own copy.
    await _pump(tester);

    final anchor = find.byWidgetPredicate(
      (w) => w is TourAnchor && w.id == 'account.kitchen',
    );
    expect(anchor, findsOneWidget);
    expect(
      find.descendant(of: anchor, matching: find.text('Kitchen')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: anchor, matching: find.text('Money in')),
      findsNothing,
      reason: 'the hole is the row alone',
    );
  });

  testWidgets("the Claude row says the household key's status", (tester) async {
    await _pump(
      tester,
      overrides: [
        claudeKeyProvider.overrideWithValue(
          const ClaudeKey(state: ClaudeKeyState.set, last4: 'ab12'),
        ),
      ],
    );
    await _scrollTo(tester, find.text('Claude key'));

    expect(find.text('Claude key'), findsOneWidget);
    expect(find.text('set · ends in ab12'), findsOneWidget);
  });

  testWidgets('the usual portions are a row per person, live', (tester) async {
    await _pump(tester);
    await _scrollTo(tester, find.text('Jun'));

    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Jun'), findsOneWidget);
    expect(find.text('×¾'), findsOneWidget);
  });

  testWidgets('synced, the foot ends in one grey line and no row', (
    tester,
  ) async {
    await _pump(tester);
    await _scrollTo(tester, find.byKey(const ValueKey('sync-line')));

    expect(find.text('Synced · just now'), findsOneWidget);
  });

  testWidgets('stuck, the sync line becomes the foot’s first row', (
    tester,
  ) async {
    await _pump(
      tester,
      health: SyncStalled(
        queued: 3,
        since: DateTime.now().subtract(const Duration(minutes: 10)),
      ),
    );
    await _scrollTo(tester, find.text('Sign out'));

    expect(find.byKey(const ValueKey('sync-line')), findsNothing);
    final row = tester.getTopLeft(find.textContaining('reaching'));
    final tour = tester.getTopLeft(find.text('Replay the welcome tour'));
    expect(row.dy, lessThan(tour.dy), reason: 'above the tour');
  });

  testWidgets('Sign out asks first, and says the data comes back', (
    tester,
  ) async {
    await _pump(tester);

    await _scrollTo(tester, find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(find.text('Sign out?'), findsOneWidget);
    expect(find.text('Your data comes back when you sign in.'), findsOneWidget);

    // Cancelling leaves the session alone — the page is still here.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsNothing);
    expect(find.byType(AccountView), findsOneWidget);
  });

  testWidgets('wide, Every home and the foot sit side by side', (tester) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester);

    final every = tester.getTopLeft(find.text('EVERY HOME'));
    final tour = tester.getTopLeft(find.text('Replay the welcome tour'));
    expect(tour.dx, greaterThan(every.dx + 200), reason: 'its own column');
    expect(tour.dy, lessThan(every.dy + 200), reason: 'level with it');
  });
}
