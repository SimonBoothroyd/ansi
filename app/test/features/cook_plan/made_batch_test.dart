/// A batch made ahead: which jar a dish takes, and what the cook plan makes
/// of one.
library;

import 'package:ansi/core/units/recipe_measure.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan.dart';
import 'package:ansi/features/cook_plan/domain/made_batch.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:flutter_test/flutter_test.dart';

/// Monday 7 Sep 2026.
final _week = DateTime(2026, 9, 7);

MadeBatch _jar(
  String id,
  DateTime madeOn, {
  int? keeps = 180,
  DateTime? goneOn,
  double batches = 1,
  String recipeId = 'spice',
}) => MadeBatch(
  id: id,
  recipeId: recipeId,
  title: 'Garam Masala',
  batches: batches,
  madeOn: madeOn,
  keepsForDays: keeps,
  goneOn: goneOn,
);

ComponentLine _line(String of, double? quantity, [Unit? unit = tsp]) => (
  id: 'li-$of',
  subRecipeId: of,
  quantity: quantity,
  unit: unit,
  recipeMeasureId: null,
  optional: false,
);

ComponentRecipe _recipe(
  String title, {
  double? servings,
  int? keeps,
  List<YieldDenomination> yields = const [],
  List<ComponentLine> components = const [],
}) => (
  title: title,
  servingsBase: servings,
  keepsForDays: keeps,
  freezable: false,
  freezerDays: null,
  yields: yields,
  measures: const <RecipeMeasure>[],
  components: components,
);

/// Curry on [days], wanting 2 tsp of a garam masala that makes 40 tsp.
CookPlan _plan(
  List<int> days, {
  List<MadeBatch> jars = const [],
  double? quantity = 2,
  List<YieldDenomination> yields = const [(qty: 40, unit: tsp)],
  ComponentRecipe? paste,
  List<ComponentLine> spiceNeeds = const [],
}) => buildCookPlan(
  [
    if (days.isNotEmpty)
      PlannedRecipe(
        recipeId: 'curry',
        title: 'Chicken Curry',
        servingsBase: 4,
        keepsForDays: 0,
        meals: [
          for (final d in days)
            CoveredMeal(
              dayOfWeek: d,
              mealSlot: 'Dinner',
              portions: 8,
              entryId: 'e$d',
            ),
        ],
      ),
  ],
  components: {
    'curry': _recipe(
      'Chicken Curry',
      servings: 4,
      components: [
        if (paste == null) _line('spice', quantity) else _line('paste', 1, cup),
      ],
    ),
    'paste': ?paste,
    'spice': _recipe(
      'Garam Masala',
      keeps: 180,
      yields: yields,
      components: spiceNeeds,
    ),
    'salt': _recipe('Salt Mix', yields: const [(qty: 10, unit: tsp)]),
  },
  jars: jars,
  weekStart: _week,
);

void main() {
  group('which jar', () {
    test('is there from the day it is made until the day it is gone', () {
      final jar = _jar('a', DateTime(2026, 9, 6), goneOn: DateTime(2026, 9, 9));
      expect(jar.onHandOn(DateTime(2026, 9, 5)), isFalse);
      expect(jar.onHandOn(DateTime(2026, 9, 6)), isTrue);
      expect(jar.onHandOn(DateTime.utc(2026, 9, 6)), isTrue);
      expect(jar.onHandOn(DateTime(2026, 9, 8)), isTrue);
      expect(jar.onHandOn(DateTime(2026, 9, 9)), isFalse);
      // A dish cooked the day it went is the one that finished it.
      expect(jar.onHandOn(DateTime(2026, 9, 9), cooked: true), isTrue);
      expect(jar.onHandOn(DateTime(2026, 9, 10), cooked: true), isFalse);
    });

    test(
      'is good through its last day, and has no date with no shelf life',
      () {
        final jar = _jar('a', DateTime(2026, 9, 6), keeps: 2);
        expect(jar.goodTill, DateTime(2026, 9, 8));
        expect(jar.pastDateOn(DateTime(2026, 9, 8)), isFalse);
        expect(jar.pastDateOn(DateTime(2026, 9, 9)), isTrue);
        final undated = _jar('b', DateTime(2020), keeps: null);
        expect(undated.goodTill, isNull);
        expect(undated.pastDateOn(DateTime(2026)), isFalse);
      },
    );

    test('the oldest in date, else the oldest, never another recipe’s', () {
      final day = DateTime(2026, 9, 10);
      final past = _jar('past', DateTime(2026, 9), keeps: 2);
      final older = _jar('older', DateTime(2026, 9, 2));
      final newer = _jar('newer', DateTime(2026, 9, 5));
      expect(
        [
          for (final j in jarsFor([newer, past, older], 'spice', day)) j.id,
        ],
        ['older', 'newer', 'past'],
      );
      expect(jarsFor([older], 'paste', day), isEmpty);
      expect(jarsFor([older], 'spice', DateTime(2026, 9)), isEmpty);
    });

    test('on hand reads soonest out of date first, the undated last', () {
      final today = DateTime(2026, 9, 10);
      expect(
        [
          for (final j in onHand([
            _jar('undated', DateTime(2026, 9), keeps: null),
            _jar('long', DateTime(2026, 9, 2)),
            _jar('soon', DateTime(2026, 9, 9), keeps: 5),
            _jar('tomorrow', DateTime(2026, 9, 11)),
            _jar('gone', DateTime(2026, 9), goneOn: DateTime(2026, 9, 3)),
          ], today))
            j.id,
        ],
        ['soon', 'long', 'undated'],
      );
    });
  });

  group('the cook plan', () {
    test('a week with no meals still makes the batch, on its day', () {
      final plan = _plan(
        const [],
        jars: [_jar('a', DateTime(2026, 9, 13), batches: 2)],
      );
      final session = plan.recipes.single.sessions.single;
      expect(session.isMadeAhead, isTrue);
      expect(session.isMeal, isFalse);
      expect(session.cookDay, 6);
      expect(session.scaleFactor, 2);
      expect(session.covers, isEmpty);
      expect(plan.recipes.single.mealSessions, isEmpty);
      expect(plan.recipes.single.componentSessions, isEmpty);
      expect(plan.isEmpty, isFalse);
      expect(plan.madeAhead.single.batches, 2);
    });

    test('a batch of another week is not made in this one', () {
      final plan = _plan(
        const [],
        jars: [
          _jar('a', DateTime(2026, 9, 6)),
          _jar('b', DateTime(2026, 9, 14)),
        ],
      );
      expect(plan.isEmpty, isTrue);
    });

    test('its own sub-recipe is cooked for it', () {
      final plan = _plan(
        const [],
        jars: [_jar('a', DateTime(2026, 9, 8), batches: 2)],
        spiceNeeds: [_line('salt', 1)],
      );
      final salt = plan.recipes.firstWhere((r) => r.recipeId == 'salt');
      expect(salt.componentSessions.single.batchesToCook, closeTo(0.2, 1e-9));
      expect(salt.componentSessions.single.demandedBy, ['Garam Masala']);
    });

    test('a dish takes it from the jar, and cooks and buys none', () {
      final plan = _plan([1], jars: [_jar('a', DateTime(2026, 9, 6))]);
      expect(plan.recipes.map((r) => r.recipeId), ['curry']);
      final use = plan.recipes.single.sessions.single.fromJars.single;
      expect(use.title, 'Garam Masala');
      expect(use.madeOn, DateTime(2026, 9, 6));
      // Two batches of curry, 2 tsp each.
      expect(use.quantity, 4);
      expect(use.unit, tsp);
      expect(use.batches, closeTo(0.1, 1e-9));
      expect(use.pastDate, isFalse);
    });

    test('only the dishes cooked after it was made', () {
      final plan = _plan([1, 4], jars: [_jar('a', DateTime(2026, 9, 9))]);
      final curry = plan.recipes.firstWhere((r) => r.recipeId == 'curry');
      expect(curry.sessions[0].fromJars, isEmpty);
      expect(curry.sessions[1].fromJars, hasLength(1));
      final spice = plan.recipes.firstWhere((r) => r.recipeId == 'spice');
      // Tuesday's own small batch, and Wednesday's made ahead.
      expect(spice.componentSessions.single.demands.single.cookDay, 1);
      expect(spice.madeAheadSessions.single.cookDay, 2);
    });

    test('made and used on one day counts as made first', () {
      final plan = _plan([2], jars: [_jar('a', DateTime(2026, 9, 9))]);
      final curry = plan.recipes.firstWhere((r) => r.recipeId == 'curry');
      expect(curry.sessions.single.fromJars, hasLength(1));
      final spice = plan.recipes.firstWhere((r) => r.recipeId == 'spice');
      expect(spice.componentSessions, isEmpty);
    });

    test('gone, it is cooked for again, and the days before still used it', () {
      final plan = _plan(
        [0, 3],
        jars: [_jar('a', DateTime(2026, 9, 6), goneOn: DateTime(2026, 9, 9))],
      );
      final curry = plan.recipes.firstWhere((r) => r.recipeId == 'curry');
      expect(curry.sessions[0].fromJars, hasLength(1));
      expect(curry.sessions[1].fromJars, isEmpty);
      final spice = plan.recipes.firstWhere((r) => r.recipeId == 'spice');
      expect(spice.componentSessions.single.demands.single.cookDay, 3);
    });

    test('past its date it is still used, and says so', () {
      final plan = _plan([1], jars: [_jar('a', DateTime(2026, 9), keeps: 3)]);
      expect(
        plan.recipes.single.sessions.single.fromJars.single.pastDate,
        isTrue,
      );
    });

    test('an amount nothing can work out is no gap with a jar there', () {
      final jars = [_jar('a', DateTime(2026, 9, 6))];
      expect(_plan([1], quantity: null).gaps, hasLength(1));
      final numberless = _plan([1], quantity: null, jars: jars);
      expect(numberless.gaps, isEmpty);
      final use = numberless.recipes.single.sessions.single.fromJars.single;
      expect((use.quantity, use.batches), (null, null));
      expect(_plan([1], yields: const []).gaps, hasLength(1));
      expect(_plan([1], yields: const [], jars: jars).gaps, isEmpty);
    });

    test('a sub-recipe’s own line for it is taken from the jar too', () {
      final plan = _plan(
        [1],
        jars: [_jar('a', DateTime(2026, 9, 6))],
        paste: _recipe(
          'Curry Paste',
          yields: const [(qty: 2, unit: cup)],
          components: [_line('spice', 4)],
        ),
      );
      final use = plan.recipes
          .firstWhere((r) => r.recipeId == 'curry')
          .sessions
          .single
          .fromJars
          .single;
      expect(use.via, 'Curry Paste');
      // One batch of paste, for two batches of curry at half each.
      expect(use.quantity, closeTo(4, 1e-9));
      // The paste itself is still cooked.
      expect(
        plan.recipes.map((r) => r.recipeId),
        unorderedEquals(['curry', 'paste']),
      );
    });

    test('a recipe planned as a meal and made ahead keeps the two apart', () {
      final plan = _plan(
        [1],
        jars: [_jar('a', DateTime(2026, 9, 12), recipeId: 'curry')],
      );
      final curry = plan.recipes.firstWhere((r) => r.recipeId == 'curry');
      expect(curry.mealSessions.single.totalPortions, 8);
      expect(curry.madeAheadSessions.single.batchesToCook, 1);
      expect(curry.portionsThisWeek, 8);
    });

    test('a batch of a deleted recipe cooks and buys nothing', () {
      final plan = _plan(
        const [],
        jars: [_jar('a', DateTime(2026, 9, 8), recipeId: 'deleted')],
      );
      expect(plan.isEmpty, isTrue);
    });
  });
}
