/// The home's settings and the usual portions on `/account` (plan 0071): a
/// `−`/`+` row per member, a quarter at a time within ¼..3, and a tap on the
/// number to type one; and, in the open home card, the day the week starts
/// on, the money and the kitchen.
library;

import 'package:ansi/core/money.dart';
import 'package:ansi/core/sync/sync_health.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/household_repository.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/planning/data/planning_providers.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/household_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/fake_planning_repository.dart';
import '../../helpers/forui_semantics.dart';

const _roster = [
  Member(id: 'm1', displayName: 'Ada'),
  Member(id: 'm2', displayName: 'Jun', portionFactor: 0.75),
];

/// Records the flip the control asks for, and can refuse it — the server side
/// of D4, without a server.
class _FakeHouseholdRepository implements HouseholdRepository {
  _FakeHouseholdRepository({this.shape = WeekShape.monday, this.fails = false});

  final WeekShape shape;
  final bool fails;

  /// Every `startsOn` the control asked the server for, in order.
  final flips = <int>[];

  @override
  Stream<WeekShape> watchWeekShape() => Stream.value(shape);

  @override
  Future<void> setWeekStart(int startsOn) async {
    flips.add(startsOn);
    if (fails) throw StateError('no');
  }

  @override
  Stream<Currency> watchCurrency() => Stream.value(Currency.usd);
}

/// The section with a household repository behind it, and the two facts the
/// week control reads: the shape on file and whether the server is reachable.
Future<_FakeHouseholdRepository> _openWeekControl(
  WidgetTester tester, {
  WeekShape shape = WeekShape.monday,
  bool reachable = true,
  bool fails = false,
}) async {
  final household = _FakeHouseholdRepository(shape: shape, fails: fails);
  await tester.pumpWidget(
    _host([
      planningRepositoryProvider.overrideWithValue(FakePlanningRepository()),
      householdRepositoryProvider.overrideWithValue(household),
      weekShapeProvider.overrideWithValue(shape),
      serverReachableProvider.overrideWith((ref) => Stream.value(reachable)),
    ]),
  );
  await tester.pumpAndSettle();
  return household;
}

/// The kitchen row, unset; the kitchen has its own test.
final _kitchenUnset = <Override>[
  homeKitchenProvider.overrideWith((ref) => Stream.value(null)),
];

/// The two sections on their own — `/account` lays them out in the home card
/// and under *Every home*, and this exercises them without the page around.
Widget _host(List<Override> overrides) => ProviderScope(
  overrides: [..._kitchenUnset, ...overrides],
  child: MaterialApp(
    home: const FScaffold(
      child: SingleChildScrollView(
        child: Column(children: [ThisHomeSettings(), UsualPortions()]),
      ),
    ),
    builder: (context, child) => FTheme(
      data: ansiThemeData(),
      child: FToaster(child: child!),
    ),
  ),
);

Future<FakePlanningRepository> _open(
  WidgetTester tester, {
  List<Member> roster = _roster,
}) async {
  final repo = FakePlanningRepository(roster);
  await tester.pumpWidget(
    _host([planningRepositoryProvider.overrideWithValue(repo)]),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// The [icon] button on member [id]'s row.
Finder _step(String id, IconData icon) => find.descendant(
  of: find.byKey(ValueKey('portion-$id')),
  matching: find.byIcon(icon),
);

/// Member [id]'s portion, as the number between the buttons.
Finder _number(String id, String text) => find.descendant(
  of: find.byKey(ValueKey('portion-$id')),
  matching: find.text(text),
);

/// Opens member [id]'s field, types [text] and presses Done. A field opening
/// with the semantics tree live trips Forui's framework assertion.
Future<void> _type(
  WidgetTester tester,
  String id,
  String now,
  String text,
) async {
  filterForuiSemanticsAssertions();
  await tester.tap(_number(id, now));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(ValueKey('portion-field-$id')), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the currency is said, never offered to change', (tester) async {
    await _open(tester);

    expect(find.text('Money in'), findsOneWidget);
    expect(find.byKey(const ValueKey('household-currency')), findsOneWidget);
    expect(find.text(r'$ USD'), findsOneWidget);
    expect(find.text('€ EUR'), findsNothing, reason: 'no chips to pick from');
  });

  testWidgets('the kitchen row says it is not set yet', (tester) async {
    await _open(tester);

    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text('not set yet'), findsOneWidget);
  });

  testWidgets('someone away says so, and nobody can switch it by hand', (
    tester,
  ) async {
    // A phone's width: the sentence wraps rather than ending in `…`.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 874);
    addTearDown(tester.view.reset);
    await _open(
      tester,
      roster: const [
        Member(id: 'm1', displayName: 'Ada'),
        Member(id: 'm2', displayName: 'Jun', isHere: false),
      ],
    );

    final away = find.text('away · not on new meals until they move here');
    expect(away, findsOneWidget);
    expect(
      tester.renderObject<RenderParagraph>(away).didExceedMaxLines,
      isFalse,
      reason: 'said in full',
    );
    expect(find.byType(FSwitch), findsNothing);
  });

  testWidgets('a row per member, reading the factor on file', (tester) async {
    await _open(tester);

    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Jun'), findsOneWidget);
    expect(_number('m1', '×1'), findsOneWidget);
    expect(_number('m2', '×¾'), findsOneWidget);
    // No chips any more, and no foot line saying what the factors add to.
    expect(find.text('×½'), findsNothing);
    expect(find.textContaining('counts as'), findsNothing);
  });

  testWidgets('− and + write for THAT member, a quarter at a time — either '
      'may set either', (tester) async {
    final repo = await _open(tester);

    await tester.tap(_step('m2', FLucideIcons.minus));
    await tester.pumpAndSettle();
    expect(repo.factorWrites, [('m2', 0.5)]);
    expect(_number('m2', '×½'), findsOneWidget, reason: 'the write lands');

    await tester.tap(_step('m1', FLucideIcons.plus));
    await tester.pumpAndSettle();
    expect(repo.factorWrites, [('m2', 0.5), ('m1', 1.25)]);
  });

  testWidgets('the floor and the ceiling: ¼ and 3 are the last steps', (
    tester,
  ) async {
    final repo = await _open(
      tester,
      roster: const [
        Member(id: 'm1', displayName: 'Ada', portionFactor: 0.25),
        Member(id: 'm2', displayName: 'Jun', portionFactor: 3),
      ],
    );

    await tester.tap(_step('m1', FLucideIcons.minus));
    await tester.tap(_step('m2', FLucideIcons.plus));
    await tester.pumpAndSettle();
    expect(repo.factorWrites, isEmpty);
  });

  testWidgets('a tap on the number types one, read as an amount is', (
    tester,
  ) async {
    final repo = await _open(tester);

    await _type(tester, 'm1', '×1', '3/4');
    expect(repo.factorWrites, [('m1', 0.75)]);
    expect(_number('m1', '×¾'), findsOneWidget);
  });

  testWidgets('an off-quarter portion is kept as typed, and − and + move to '
      'the quarter beside it', (tester) async {
    final repo = await _open(tester);

    await _type(tester, 'm1', '×1', '2/3');
    expect(repo.factorWrites, [('m1', 2 / 3)]);
    expect(_number('m1', '×⅔'), findsOneWidget, reason: 'prints as ⅔');

    await tester.tap(_step('m1', FLucideIcons.plus));
    await tester.pumpAndSettle();
    expect(repo.factorWrites.last, ('m1', 0.75));
  });

  testWidgets('what it cannot read puts the old value back', (tester) async {
    final repo = await _open(tester);

    await _type(tester, 'm2', '×¾', 'lots');
    await _type(tester, 'm2', '×¾', '5');
    expect(repo.factorWrites, isEmpty);
    expect(_number('m2', '×¾'), findsOneWidget);
  });

  group('the week', () {
    testWidgets('offers the two spans, with the one on file lit, and no note', (
      tester,
    ) async {
      await _openWeekControl(tester);

      expect(find.text('WEEK'), findsOneWidget);
      expect(find.text('Sun – Sat'), findsOneWidget);
      expect(find.text('Mon – Sun'), findsOneWidget);
      expect(find.textContaining('shop covers'), findsNothing);
    });

    test('a span is named from the week shape, whatever day it starts on', () {
      expect(weekSpanLabel(WeekShape.sunday), 'Sun – Sat');
      expect(weekSpanLabel(WeekShape.monday), 'Mon – Sun');
      expect(weekSpanLabel(const WeekShape(DateTime.saturday)), 'Sat – Fri');
    });

    testWidgets('asks before it moves the weeks, and the RPC carries the '
        'ISO weekday', (tester) async {
      final household = await _openWeekControl(tester);

      await tester.tap(find.text('Sun – Sat'));
      await tester.pumpAndSettle();

      // The confirm names the span picked, and nothing has been asked of the
      // server yet.
      expect(find.text('Run weeks Sun – Sat?'), findsOneWidget);
      expect(
        find.text('Your planned weeks will shift to match.'),
        findsOneWidget,
      );
      expect(household.flips, isEmpty);

      // The confirm is the span again: the chip's own words.
      await tester.tap(find.text('Sun – Sat').last);
      await tester.pumpAndSettle();

      // 7 is Sunday as an ISO weekday, which is what the column stores.
      expect(household.flips, [DateTime.sunday]);
    });

    testWidgets('cancelling asks the server for nothing', (tester) async {
      final household = await _openWeekControl(tester);

      await tester.tap(find.text('Sun – Sat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(household.flips, isEmpty);
      expect(find.text('Run weeks Sun – Sat?'), findsNothing);
    });

    testWidgets('tapping the span already on file does nothing at all', (
      tester,
    ) async {
      final household = await _openWeekControl(tester);

      await tester.tap(find.text('Mon – Sun'));
      await tester.pumpAndSettle();

      expect(find.text('Run weeks Mon – Sun?'), findsNothing);
      expect(household.flips, isEmpty);
    });

    testWidgets('offline the chips are inert, and say why', (tester) async {
      final household = await _openWeekControl(tester, reachable: false);

      expect(find.text('needs a connection'), findsOneWidget);

      await tester.tap(find.text('Sun – Sat'));
      await tester.pumpAndSettle();

      // No confirm, no call: a control that cannot act does not pretend to.
      expect(find.text('Run weeks Sun – Sat?'), findsNothing);
      expect(household.flips, isEmpty);
    });

    testWidgets('a refused flip leaves the amber line, and the tap', (
      tester,
    ) async {
      final household = await _openWeekControl(tester, fails: true);

      await tester.tap(find.text('Sun – Sat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sun – Sat').last);
      await tester.pumpAndSettle();

      expect(household.flips, [DateTime.sunday]);
      expect(find.text('couldn’t move your weeks · try again'), findsOneWidget);
      // Still a control: the retry is the same tap.
      await tester.tap(find.text('Sun – Sat'));
      await tester.pumpAndSettle();
      expect(find.text('Run weeks Sun – Sat?'), findsOneWidget);
    });

    testWidgets('a Sunday household has its own span lit', (tester) async {
      final household = await _openWeekControl(tester, shape: WeekShape.sunday);

      await tester.tap(find.text('Sun – Sat'));
      await tester.pumpAndSettle();
      expect(find.text('Run weeks Sun – Sat?'), findsNothing);

      await tester.tap(find.text('Mon – Sun'));
      await tester.pumpAndSettle();
      expect(find.text('Run weeks Mon – Sun?'), findsOneWidget);
      expect(household.flips, isEmpty);
    });
  });
}
