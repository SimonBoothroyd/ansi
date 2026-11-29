/// The Households section of `/account` (0062): the list, and the four doors.
///
/// The server is a fake repository and the session a fake controller that
/// records which household it was asked to move to, so these test what the
/// section asks for and what it says back, not the move itself (that is
/// `session_test.dart`).
library;

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/sync/sync_health.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/households_repository.dart';
import 'package:ansi/features/account/presentation/households_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/forui_semantics.dart';

const _home = HouseholdChoice(
  id: 'h1',
  name: 'Home',
  currency: 'USD',
  owns: false,
  current: true,
  memberNames: ['Simon', 'Wren'],
);

const _abroad = HouseholdChoice(
  id: 'h2',
  name: 'Abroad',
  currency: 'EUR',
  owns: true,
  current: false,
  memberNames: ['Wren'],
);

class _FakeHouseholds implements HouseholdsRepository {
  _FakeHouseholds(this.list);

  List<HouseholdChoice> list;
  bool offline = false;
  HouseholdRefused? refuse;
  final created = <({String name, String currency, String? forkFrom})>[];
  final left = <String>[];

  Future<T> _answer<T>(T value) async {
    if (offline) throw Exception('offline');
    if (refuse != null) throw refuse!;
    return value;
  }

  @override
  Future<List<HouseholdChoice>> households() =>
      offline ? Future.error(Exception('offline')) : Future.value(list);

  @override
  Future<String> createHousehold({
    required String name,
    required String currency,
    String? forkFrom,
  }) {
    created.add((name: name, currency: currency, forkFrom: forkFrom));
    return _answer('h-new');
  }

  @override
  Future<String> joinWithCode(String code) => _answer('h-joined');

  @override
  Future<String> chooseHousehold(String householdId) => _answer(householdId);

  @override
  Future<HouseholdInvite> makeInvite() =>
      _answer(HouseholdInvite(code: 'ABCDEFGH', expiresAt: DateTime(2026, 12)));

  @override
  Future<String> leaveHousehold(String householdId) {
    left.add(householdId);
    return _answer('h1');
  }
}

/// Records where the section asked the phone to move, after the server call.
class _FakeSession extends SessionController {
  final movedTo = <String>[];

  @override
  SessionState build() => const SessionReady((userId: 'u1', householdId: 'h1'));

  @override
  Future<void> switchHousehold(Future<String> Function() choose) async {
    movedTo.add(await choose());
  }
}

Future<(_FakeHouseholds, _FakeSession)> _pump(
  WidgetTester tester,
  List<HouseholdChoice> list, {
  bool offline = false,
}) async {
  // Every sheet and dialog here opens with the semantics tree live.
  filterForuiSemanticsAssertions();
  final repo = _FakeHouseholds(list)..offline = offline;
  final session = _FakeSession();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        householdsRepositoryProvider.overrideWithValue(repo),
        sessionControllerProvider.overrideWith(() => session),
        serverReachableProvider.overrideWith((ref) => Stream.value(!offline)),
      ],
      child: MaterialApp(
        home: const Scaffold(
          body: SingleChildScrollView(child: HouseholdsSection()),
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

void main() {
  testWidgets('every household is listed, the phone’s own marked', (
    tester,
  ) async {
    await _pump(tester, [_home, _abroad]);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Simon · Wren'), findsOneWidget);
    expect(find.text('this phone'), findsOneWidget);
    expect(find.text('Abroad'), findsOneWidget);
    expect(find.text('Wren · yours · €'), findsOneWidget);
    expect(find.text('Move here'), findsOneWidget);
    // Home is full, and she already owns Abroad.
    expect(find.text('Invite someone'), findsNothing);
    expect(find.text('Start your own household'), findsNothing);
    expect(find.text('Join with a code'), findsOneWidget);
  });

  testWidgets('offline, it says the doors need a connection', (tester) async {
    await _pump(tester, [_home], offline: true);

    expect(find.text('Your households need a connection'), findsOneWidget);
    expect(find.text('Join with a code'), findsNothing);
  });

  testWidgets('moving to another household goes through the session', (
    tester,
  ) async {
    final (_, session) = await _pump(tester, [_home, _abroad]);

    await tester.tap(find.text('Abroad'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Home stays as it is'), findsOneWidget);

    await tester.tap(find.text('Move this phone here'));
    await tester.pumpAndSettle();
    expect(session.movedTo, ['h2']);
  });

  testWidgets('leaving asks first, and says what goes', (tester) async {
    final (repo, session) = await _pump(tester, [_home, _abroad]);

    await tester.tap(find.text('Abroad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave Abroad'));
    await tester.pumpAndSettle();

    expect(find.text('Leave Abroad?'), findsOneWidget);
    expect(find.textContaining('Abroad and everything in it goes'), findsOne);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();

    expect(repo.left, ['h2']);
    expect(session.movedTo, isEmpty, reason: 'leaving another moves nothing');
  });

  testWidgets('an invite shows its code in two halves', (tester) async {
    const alone = HouseholdChoice(
      id: 'h1',
      name: 'Home',
      currency: 'USD',
      owns: true,
      current: true,
      memberNames: ['Simon'],
    );
    await _pump(tester, [alone]);

    await tester.tap(find.text('Invite someone'));
    await tester.pumpAndSettle();

    expect(find.text('ABCD-EFGH'), findsOneWidget);
    expect(find.textContaining('Works once, for two days'), findsOneWidget);
  });

  testWidgets('a code that seats nobody says why, in the dialog', (
    tester,
  ) async {
    final (repo, session) = await _pump(tester, [_home, _abroad]);
    repo.refuse = HouseholdRefused(JoinRefusal.expired.message);

    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('join-code')), 'abcd');
    await tester.pump();
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    expect(find.text(JoinRefusal.expired.message), findsOneWidget);
    expect(session.movedTo, isEmpty);

    repo.refuse = null;
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(session.movedTo, ['h-joined']);
    expect(find.text('Join a household'), findsNothing);
  });

  testWidgets('starting your own copies this household by default, and says '
      'when prices stay behind', (tester) async {
    final (repo, session) = await _pump(tester, [_home]);

    await tester.tap(find.text('Start your own household'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('household-name')),
      'Abroad',
    );
    await tester.tap(find.byKey(const ValueKey('currency-EUR')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved prices stay behind.'), findsOneWidget);

    await tester.tap(find.text('Start it'));
    await tester.pumpAndSettle();

    expect(repo.created.single, (
      name: 'Abroad',
      currency: 'EUR',
      forkFrom: 'h1',
    ));
    expect(session.movedTo, ['h-new']);
  });

  testWidgets('starting fresh copies nothing', (tester) async {
    final (repo, _) = await _pump(tester, [_home]);

    await tester.tap(find.text('Start your own household'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('household-name')),
      'Mine',
    );
    await tester.tap(find.byKey(const ValueKey('household-copy')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start it'));
    await tester.pumpAndSettle();

    expect(repo.created.single.forkFrom, isNull);
    expect(repo.created.single.currency, 'USD');
  });

  test('a household line names who, whose and which money', () {
    expect(householdLine(_home), 'Simon · Wren');
    expect(householdLine(_abroad), 'Wren · yours · €');
  });
}
