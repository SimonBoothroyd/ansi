/// The homes section of `/account`: one household, a card per home (the one
/// lived in open), *Add a home* and *Invite someone* under them, and the two
/// acts that leave this household on the header's `⋯`.
///
/// The server is a fake repository and the session a fake controller that
/// records which home it was asked to follow to, so these test what the
/// section asks for and what it says back, not the move itself (that is
/// `session_test.dart`).
library;

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/sync/sync_health.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/households_repository.dart';
import 'package:ansi/features/account/presentation/households_section.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/forui_semantics.dart';

const _oak = Home(
  id: 'oak',
  name: 'Oak Road',
  currency: 'USD',
  weekStartsOn: 1,
  members: [
    HomeMember(id: 'm-sam', name: 'Sam', here: true),
    HomeMember(id: 'm-wren', name: 'Wren', here: false, me: true),
  ],
);

const _lisbon = Home(
  id: 'lis',
  name: 'Lisbon',
  currency: 'EUR',
  weekStartsOn: 1,
  members: [HomeMember(id: 'm-wren2', name: 'Wren', here: true, me: true)],
);

const _both = Household(homes: [_oak, _lisbon]);

/// Wren alone, in one home.
const _alone = Household(
  homes: [
    Home(
      id: 'lis',
      name: 'Lisbon',
      currency: 'EUR',
      weekStartsOn: 1,
      members: [HomeMember(id: 'm-wren2', name: 'Wren', me: true)],
    ),
  ],
);

class _FakeHouseholds implements HouseholdsRepository {
  _FakeHouseholds(this.value);

  Household value;
  bool offline = false;
  HouseholdRefused? refuse;
  final calls = <String>[];

  Future<T> _answer<T>(String call, T value) async {
    calls.add(call);
    if (offline) throw Exception('offline');
    if (refuse != null) throw refuse!;
    return value;
  }

  @override
  Future<Household> household() =>
      offline ? Future.error(Exception('offline')) : Future.value(value);

  @override
  Future<String> moveTo(String homeId) => _answer('move $homeId', homeId);

  @override
  Future<String> addHome({
    required String name,
    required String currency,
    required String from,
  }) => _answer('add $name $currency from $from', 'new-home');

  @override
  Future<String> startHousehold({
    required String name,
    required String currency,
  }) => _answer('start $name $currency', 'fresh');

  @override
  Future<String> joinHousehold(String code) => _answer('join $code', 'theirs');

  @override
  Future<HouseholdInvite> makeInvite() => _answer(
    'invite',
    HouseholdInvite(code: 'ABCDEFGH', expiresAt: DateTime(2026, 12)),
  );
}

/// Records where the section asked the phone to follow, after the server
/// call.
class _FakeSession extends SessionController {
  final movedTo = <String>[];

  @override
  SessionState build() =>
      const SessionReady((userId: 'u1', householdId: 'lis'));

  @override
  Future<void> switchHousehold(Future<String> Function() choose) async {
    movedTo.add(await choose());
  }
}

Future<(_FakeHouseholds, _FakeSession)> _pump(
  WidgetTester tester,
  Household household, {
  bool offline = false,
}) async {
  // Every sheet and dialog here opens with the semantics tree live.
  filterForuiSemanticsAssertions();
  final repo = _FakeHouseholds(household)..offline = offline;
  final session = _FakeSession();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        householdsRepositoryProvider.overrideWithValue(repo),
        sessionControllerProvider.overrideWith(() => session),
        serverReachableProvider.overrideWith((ref) => Stream.value(!offline)),
        // This phone's own copy of the home it shows, for the offline card.
        homeNameProvider.overrideWith((ref) => Stream.value('Lisbon')),
      ],
      child: MaterialApp(
        home: const Scaffold(
          body: SingleChildScrollView(child: HouseholdHomesSection()),
        ),
        builder: (context, child) => FTheme(
          data: ansiThemeData(),
          child: FToaster(child: child!),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (repo, session);
}

Future<void> _openActs(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('household-acts')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('its homes are the cards, the one lived in marked', (
    tester,
  ) async {
    await _pump(tester, _both);

    expect(find.text('YOUR HOMES'), findsOneWidget);
    expect(find.text('Oak Road'), findsOneWidget);
    expect(find.text('Sam'), findsOneWidget, reason: 'Wren is away there');
    expect(find.text('Move here'), findsOneWidget);
    expect(find.text('Lisbon'), findsOneWidget);
    expect(find.text('Wren · €'), findsOneWidget);
    expect(find.text('you live here'), findsOneWidget);
  });

  testWidgets('offline, the home lived in still opens, and the rest say they '
      'need a connection', (tester) async {
    await _pump(tester, _both, offline: true);

    expect(find.text('Lisbon'), findsOneWidget, reason: "this phone's copy");
    expect(find.text('you live here'), findsOneWidget);
    expect(find.text('Your other homes need a connection'), findsOneWidget);
    expect(find.byKey(const ValueKey('household-acts')), findsNothing);
    expect(find.text('Add a home'), findsNothing);
    expect(find.text('Invite someone'), findsNothing);
  });

  testWidgets('a tap on another home moves you there through the session', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, _both);

    await tester.tap(find.text('Oak Road'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['move oak']);
    expect(session.movedTo, ['oak']);

    await tester.tap(find.text('Lisbon'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['move oak'], reason: 'the home lived in is no door');
  });

  testWidgets('adding and inviting are chips under the cards; the ⋯ holds '
      'the two acts that leave this household', (tester) async {
    await _pump(tester, _both);
    expect(find.text('Add a home'), findsOneWidget);
    expect(find.text('Invite someone'), findsOneWidget);
    expect(find.text('Start a new household'), findsNothing);

    await _openActs(tester);
    for (final act in ['Start a new household', 'Join another household']) {
      expect(find.text(act), findsOneWidget, reason: act);
    }
    expect(find.text('Add a home'), findsOneWidget, reason: 'the chip only');
    expect(find.textContaining('Leave'), findsNothing);
    expect(find.textContaining('Delete'), findsNothing);
  });

  testWidgets('adding a home adds it to this household, and moves there', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, _both);
    await tester.tap(find.text('Add a home'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('home-name')), 'Cabin');
    await tester.pump();
    await tester.tap(find.text('Add it'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Leave'), findsNothing, reason: 'no leaving');
    expect(repo.calls, ['add Cabin EUR from lis']);
    expect(session.movedTo, ['new-home']);
  });

  testWidgets('starting a household asks first, naming who it stays with', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, _both);
    await _openActs(tester);
    await tester.tap(find.text('Start a new household'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('home-name')), 'Flat');
    await tester.tap(find.byKey(const ValueKey('currency-GBP')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start it'));
    await tester.pumpAndSettle();

    expect(find.text('Leave Oak Road · Lisbon?'), findsOneWidget);
    expect(
      find.text(
        'Your name, your ticks and your place on its meals go. Its recipes, '
        'weeks, Shop and receipts stay with Sam.',
      ),
      findsOneWidget,
    );
    _expectOrdinary(tester, 'Leave and start');

    await tester.tap(find.text('Leave and start'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['start Flat GBP']);
    expect(session.movedTo, ['fresh']);
  });

  testWidgets('a refused start says why in the sheet, and moves nothing', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, _both);
    repo.refuse = const HouseholdRefused('A household needs a name.');
    await _openActs(tester);
    await tester.tap(find.text('Start a new household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('home-name')), 'Flat');
    await tester.pump();
    await tester.tap(find.text('Start it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave and start'));
    await tester.pumpAndSettle();

    expect(find.text('A household needs a name.'), findsOneWidget);
    expect(session.movedTo, isEmpty);
  });

  testWidgets('a cancelled leave changes nothing', (tester) async {
    final (repo, session) = await _pump(tester, _both);
    await _openActs(tester);
    await tester.tap(find.text('Start a new household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('home-name')), 'Flat');
    await tester.pump();
    await tester.tap(find.text('Start it'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(session.movedTo, isEmpty);
  });

  testWidgets('the last one out is told the household is deleted', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, _alone);
    await _openActs(tester);
    await tester.tap(find.text('Join another household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('join-code')), 'abcd');
    await tester.pump();
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    expect(find.text('Leave Lisbon?'), findsOneWidget);
    expect(
      find.text(
        'Lisbon will be deleted, with its homes, recipes, weeks, Shop, '
        'receipts and prices.',
      ),
      findsOneWidget,
    );
    _expectOrdinary(tester, 'Leave and join');

    await tester.tap(find.text('Leave and join'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['join abcd']);
    expect(session.movedTo, ['theirs']);
  });

  testWidgets('a code that seats nobody says why, under the field', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, _both);
    repo.refuse = const HouseholdRefused(
      'That code has run out. Ask for a new one.',
    );
    await _openActs(tester);
    await tester.tap(find.text('Join another household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('join-code')), 'abcd');
    await tester.pump();
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave and join'));
    await tester.pumpAndSettle();

    expect(
      find.text('That code has run out. Ask for a new one.'),
      findsOneWidget,
    );
    expect(session.movedTo, isEmpty);
    expect(find.text('Join another household'), findsOneWidget);
  });

  testWidgets('an invite shows its code in two halves', (tester) async {
    await _pump(tester, _both);
    await tester.tap(find.text('Invite someone'));
    await tester.pumpAndSettle();

    expect(find.text('ABCD-EFGH'), findsOneWidget);
    expect(find.textContaining('Works once, for two days'), findsOneWidget);
  });

  test('a home line names who lives there and its money', () {
    expect(homeLine(_oak), 'Sam');
    expect(homeLine(_lisbon), 'Wren · €');
  });

  test('the leaving words list everyone else once, by name', () {
    const three = Household(
      homes: [
        _oak,
        Home(
          id: 'x',
          name: 'Cabin',
          currency: 'USD',
          weekStartsOn: 1,
          members: [
            HomeMember(id: 'm-kit', name: 'Kit'),
            HomeMember(id: 'm-jo', name: 'Jo'),
            HomeMember(id: 'm-sam2', name: 'Sam'),
            HomeMember(id: 'm-wren3', name: 'Wren', me: true),
          ],
        ),
      ],
    );
    final words = leavingWords(three);
    expect(words.title, 'Leave Oak Road · Cabin?');
    expect(words.body, endsWith('stay with Sam, Kit and Jo.'));
  });
}

/// The confirm is ordinary: not red, and never "can't be undone".
void _expectOrdinary(WidgetTester tester, String confirm) {
  final button = tester.widget<FButton>(
    find.ancestor(of: find.text(confirm), matching: find.byType(FButton)),
  );
  expect(button.variant, isNot(FButtonVariant.destructive));
  expect(find.textContaining('undone'), findsNothing);
}
