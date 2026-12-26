/// What is left in each jar made ahead: counted down by the dishes cooked,
/// put right by hand, and short for a dish still to come.
library;

import 'package:ansi/core/units/recipe_measure.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan.dart';
import 'package:ansi/features/cook_plan/domain/jar_count.dart';
import 'package:ansi/features/cook_plan/domain/made_batch.dart';
import 'package:ansi/features/cook_plan/presentation/made_batch_format.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:flutter_test/flutter_test.dart';

/// Monday 7 Sep 2026, and the Mondays either side.
final _week = DateTime(2026, 9, 7);
final _next = DateTime(2026, 9, 14);

/// Wednesday of [_week].
final _today = DateTime(2026, 9, 9);

const _makes600 = [(qty: 600.0, unit: g)];

MadeBatch _jar(
  String id,
  DateTime madeOn, {
  double batches = 1,
  DateTime? goneOn,
  int? keeps = 180,
  List<YieldDenomination> yields = _makes600,
}) => MadeBatch(
  id: id,
  recipeId: 'mince',
  title: 'Mincemeat',
  batches: batches,
  madeOn: madeOn,
  keepsForDays: keeps,
  goneOn: goneOn,
  yields: yields,
);

/// Pies on each of [days], day to whether somebody ticked them, taking
/// [grams] of mincemeat each time.
CookPlan _pies(
  DateTime weekStart,
  List<MadeBatch> jars,
  Map<int, bool> days, {
  double? grams = 200,
}) => buildCookPlan(
  [
    if (days.isNotEmpty)
      PlannedRecipe(
        recipeId: 'pies',
        title: 'Mince Pies',
        servingsBase: 4,
        keepsForDays: 0,
        meals: [
          for (final MapEntry(key: day, value: ticked) in days.entries)
            CoveredMeal(
              dayOfWeek: day,
              mealSlot: 'Dinner',
              portions: 4,
              entryId: 'e$day',
              eatenPortions: ticked ? 2 : 0,
            ),
        ],
      ),
  ],
  components: {
    'pies': _recipe('Mince Pies', servings: 4, takes: ('mince', grams)),
    'mince': _recipe('Mincemeat', yields: _makes600, takes: ('spice', 30)),
    'spice': _recipe('Mixed Spice', yields: const [(qty: 60, unit: g)]),
  },
  jars: jars,
  weekStart: weekStart,
);

ComponentRecipe _recipe(
  String title, {
  double? servings,
  List<YieldDenomination> yields = const [],
  (String, double?)? takes,
}) => (
  title: title,
  servingsBase: servings,
  keepsForDays: 180,
  freezable: false,
  freezerDays: null,
  yields: yields,
  measures: const <RecipeMeasure>[],
  components: [
    if (takes case (final of, final amount))
      (
        id: 'li-$of',
        subRecipeId: of,
        quantity: amount,
        unit: g,
        recipeMeasureId: null,
        optional: false,
      ),
  ],
);

({Map<String, JarCount> counts, List<CookPlan> plans}) _count(
  List<MadeBatch> jars, {
  Map<int, bool> thisWeek = const {},
  Map<int, bool> nextWeek = const {},
  double? grams = 200,
  List<JarChange> changes = const [],
  DateTime? today,
}) => countJars(
  weeks: [
    (weekStart: _week, plan: _pies(_week, jars, thisWeek, grams: grams)),
    (weekStart: _next, plan: _pies(_next, jars, nextWeek, grams: grams)),
  ],
  jars: jars,
  changes: changes,
  today: today ?? _today,
);

/// Grams of the 600 g batch.
Matcher _grams(double grams) => closeTo(grams / 600, 1e-9);

List<JarUse> _uses(CookPlan plan) => [
  for (final r in plan.recipes)
    for (final s in r.sessions) ...s.fromJars,
];

void main() {
  final jar = _jar('a', DateTime(2026, 9, 6));

  test('a dish somebody ticked comes off it; one to come does not yet', () {
    final (:counts, :plans) = _count(
      [jar],
      thisWeek: {0: true, 1: true, 4: false},
    );
    expect(counts['a']!.left, _grams(200));
    final coming = counts['a']!.coming.single;
    expect((coming.day, coming.title), (DateTime(2026, 9, 11), 'Mince Pies'));
    expect(coming.short, 0);
    final uses = _uses(plans.first);
    expect(uses.last.left, _grams(200));
    expect(uses.last.short, 0);
    // Cooked already: nothing to warn about.
    expect(uses.first.left, isNull);
  });

  test('one whose day went by unticked was never cooked', () {
    final counted = _count([jar], thisWeek: {0: false, 1: true});
    expect(counted.counts['a']!.left, _grams(400));
    expect(counted.counts['a']!.coming, isEmpty);
  });

  test('today’s dish is still to come until it is ticked', () {
    expect(_count([jar], thisWeek: {2: false}).counts['a']!.left, 1);
    expect(_count([jar], thisWeek: {2: true}).counts['a']!.left, _grams(400));
  });

  test('the dishes to come share it out in order, and the last is short', () {
    final (:counts, :plans) = _count(
      [jar],
      thisWeek: {4: false},
      nextWeek: {1: false},
      grams: 400,
    );
    expect(counts['a']!.left, 1);
    expect([for (final m in counts['a']!.coming) m.short], [0, _grams(200)]);
    expect(_uses(plans.first).single.short, 0);
    final late = _uses(plans.last).single;
    expect([late.left, late.short], [_grams(200), _grams(200)]);
    expect(
      fromJarLine(late),
      'Mincemeat, 400 g, from the jar you made on 6 Sep. '
      'Only about 200 g left.',
    );
    expect(shortJarWords(late), 'about 200 g short of Mincemeat');
    expect(
      jarShortWords(counts['a']!, _today, WeekShape.monday),
      'next Tue needs 400 g',
    );
    expect(jarForWords(counts['a']!, _today, WeekShape.monday), 'for Fri');
  });

  test('exactly enough is enough', () {
    final counted = _count([jar], thisWeek: {3: false, 4: false, 5: false});
    expect([for (final m in counted.counts['a']!.coming) m.short], [0, 0, 0]);
  });

  test('what one jar lacks comes from the next, oldest in date first', () {
    final newer = _jar('b', DateTime(2026, 9, 8));
    final (:counts, :plans) = _count(
      [newer, jar],
      thisWeek: {0: true, 4: false},
      grams: 400,
    );
    expect(counts['a']!.left, _grams(200));
    expect(counts['b']!.left, 1);
    final use = _uses(plans.first).last;
    expect(use.madeOn, DateTime(2026, 9, 6));
    expect(use.alsoMadeOn, [DateTime(2026, 9, 8)]);
    expect([use.left, use.short], [_grams(800), 0]);
    expect(
      fromJarLine(use),
      'Mincemeat, 400 g, from the jars you made on 6 Sep and 8 Sep. '
      'Nothing to cook or buy.',
    );
  });

  test('an empty jar is passed over for one with some in it', () {
    final newer = _jar('b', DateTime(2026, 9, 8));
    final counted = _count(
      [jar, newer],
      thisWeek: {0: true, 4: false},
      grams: 600,
    );
    expect(counted.counts['a']!.left, 0);
    final use = _uses(counted.plans.first).last;
    expect(use.madeOn, DateTime(2026, 9, 8));
    expect(use.alsoMadeOn, isEmpty);
  });

  group('a correction', () {
    JarChange said(double grams, int day) =>
        (batchId: 'a', day: DateTime(2026, 9, day), batches: grams / 600);

    test('moves the count, and later dishes still come off it', () {
      final wed = said(-100, 9);
      expect(
        _count([jar], thisWeek: {0: true}, changes: [wed]).counts['a']!.left,
        _grams(300),
      );
      expect(
        _count(
          [jar],
          thisWeek: {0: true, 3: true},
          changes: [wed],
          today: DateTime(2026, 9, 10),
        ).counts['a']!.left,
        _grams(100),
      );
    });

    test('of a jar taken past empty lands on what was said', () {
      final before = _count([jar], thisWeek: {0: true, 1: true}, grams: 400);
      expect(before.counts['a']!.left, 0);
      expect(before.counts['a']!.box, _grams(-200));
      // 100 g said, measured from the count itself.
      final after = _count(
        [jar],
        thisWeek: {0: true, 1: true},
        grams: 400,
        changes: [said(300, 9)],
      );
      expect(after.counts['a']!.left, _grams(100));
    });

    test('does not move what an earlier dish took to another jar', () {
      final newer = _jar('b', DateTime(2026, 9, 7));
      final after = _count(
        [jar, newer],
        // 800 g by Tuesday: all of the first, 200 g of the second.
        thisWeek: {0: true, 1: true},
        grams: 400,
        changes: [said(50, 9)],
      );
      expect(after.counts['a']!.left, _grams(50));
      expect(after.counts['b']!.left, _grams(400));
    });
  });

  test('an amount nothing can work out is said, not guessed', () {
    final counted = _count([jar], thisWeek: {0: true, 4: false}, grams: null);
    final count = counted.counts['a']!;
    expect((count.left, count.uncounted), (1, 1));
    expect(jarUncountedWords(count), '1 dish not counted');
    expect(count.coming.single.batches, isNull);
    expect(_uses(counted.plans.first).last.short, 0);
  });

  test('a batch made ahead takes from another jar on its day', () {
    MadeBatch spice(DateTime on) => MadeBatch(
      id: 's',
      recipeId: 'spice',
      title: 'Mixed Spice',
      batches: 1,
      madeOn: on,
      yields: const [(qty: 60, unit: g)],
    );
    final jars = [spice(DateTime(2026, 9)), _jar('a', DateTime(2026, 9, 8))];
    expect(_count(jars).counts['s']!.left, closeTo(0.5, 1e-9));
    // Before its day it is only planned.
    final before = _count(jars, today: DateTime(2026, 9, 7)).counts['s']!;
    expect(before.left, 1);
    expect(before.coming.single.title, 'Mincemeat');
  });

  test('the dish that finished it was made with it, that day', () {
    final gone = _jar('a', DateTime(2026, 9, 6), goneOn: _today);
    expect(_uses(_pies(_week, [gone], {2: true})), hasLength(1));
    expect(_uses(_pies(_week, [gone], {2: false})), isEmpty);
  });

  group('counting starts', () {
    test('nowhere with nothing there', () {
      expect(countFrom(const []), isNull);
      expect(countFrom([_jar('a', _week, goneOn: _today)]), isNull);
    });

    test('at the oldest there, or a jar that was on hand beside it', () {
      final old = _jar('old', DateTime(2026, 3), goneOn: DateTime(2026, 7, 2));
      final beside = _jar(
        'beside',
        DateTime(2026, 7),
        goneOn: DateTime(2026, 9, 8),
      );
      final before = _jar('before', DateTime(2026), goneOn: DateTime(2026, 2));
      expect(countFrom([jar, before]), jar.madeOn);
      expect(countFrom([before, old, beside, jar]), DateTime(2026, 3));
    });
  });

  group('the words', () {
    JarCount of(double box, {List<YieldDenomination> yields = _makes600}) =>
        JarCount(
          jar: _jar('a', _week, yields: yields),
          box: box,
        );

    test('say about how much is left, the way the recipe says it', () {
      expect(jarLeftWords(of(1)), 'about 600 g left');
      expect(jarLeftWords(of(0.7213)), 'about 433 g left');
      expect(jarLeftWords(of(0)), 'none left');
      expect(jarLeftWords(of(-1)), 'none left');
      expect(
        jarLeftWords(of(1 - 2 / 36, yields: const [(qty: 12, unit: tbsp)])),
        'about 11⅓ tbsp left',
      );
      expect(
        jarLeftWords(of(0.93, yields: const [(qty: 12, unit: tbsp)])),
        'about 11¼ tbsp left',
      );
      expect(jarLeftWords(of(0.5, yields: const [])), 'about ½ batch left');
    });

    test('a jar with none left, and one past its date', () {
      final use = JarUse(
        recipeId: 'mince',
        title: 'Mincemeat',
        madeOn: DateTime(2026, 9, 6),
        lineId: 'l',
        quantity: 400,
        unit: g,
        batches: 400 / 600,
        left: 0,
        short: 400 / 600,
        pastDate: true,
      );
      expect(
        fromJarLine(use),
        'Mincemeat, 400 g, from the jar you made on 6 Sep. '
        'There’s none left. It’s past its date.',
      );
    });
  });
}
