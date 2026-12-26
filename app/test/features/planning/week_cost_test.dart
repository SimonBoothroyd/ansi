import 'package:ansi/core/units/macros.dart';
import 'package:ansi/core/units/measure.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan.dart';
import 'package:ansi/features/ingredients/domain/price.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/domain/week_cost.dart';
import 'package:ansi/features/recipes/domain/recipe_cost.dart';
import 'package:flutter_test/flutter_test.dart';

PlanEntry _meal(
  String id, {
  String? recipeId = 'r1',
  String? title = 'Curry',
  List<String> eaters = const ['m1', 'm2'],
  int? portions,
  String? ingredientId,
}) => PlanEntry(
  id: id,
  dayOfWeek: 0,
  mealSlot: 'Dinner',
  recipeId: ingredientId == null ? recipeId : null,
  ingredientId: ingredientId,
  recipeTitle: ingredientId == null ? title : null,
  ingredientName: ingredientId == null ? null : title,
  eaterIds: eaters,
  portions: portions,
);

/// A household that has never paid for anything — the reading every case
/// about RECIPES takes, so a snack's own rules are the only thing the snack
/// cases are asserting.
PriceObservation? _noPrice(String ingredientId) => null;

/// A bare-ingredient meal: `quantity` of `unit` (or of `measure`) of a row
/// this device knows the dimension of.
PlanEntry _snack(
  String id, {
  String title = 'Greek Yoghurt',
  double? quantity = 150,
  Unit? unit = g,
  Measure? measure,
  String? measureId,
  MacrosBasis basis = MacrosBasis.perG,
  double? densityGPerMl,
  double? pieceBasisAmount,
  bool known = true,
  List<String> eaters = const ['m1'],
}) => PlanEntry(
  id: id,
  dayOfWeek: 0,
  mealSlot: 'Snack',
  ingredientId: 'i1',
  ingredientName: title,
  quantity: quantity,
  unit: unit,
  measure: measure,
  measureId: measureId ?? measure?.id,
  nutrition: known
      ? (
          macros: null,
          basis: basis,
          densityGPerMl: densityGPerMl,
          pieceBasisAmount: pieceBasisAmount,
        )
      : null,
  eaterIds: eaters,
);

/// `$3.49` for 454 g — 77¢ / 100 g, the board's own example.
PriceObservation _price({
  int cents = 349,
  double pack = 454,
  MacrosBasis basis = MacrosBasis.perG,
}) => PriceObservation(
  lineId: 'l1',
  receiptId: 'r1',
  cents: cents,
  packBasisAmount: pack,
  basis: basis,
  store: "TJ's",
  purchasedAt: DateTime.utc(2026, 9, 13),
);

RecipeCostSummary _cost(double perServing) =>
    RecipeCostSummary(totalCents: perServing * 4, perServingCents: perServing);

const _unpriced = RecipeCostSummary(
  unpriced: [
    (
      lineId: 'li-1',
      name: 'Chopped tomatoes',
      reason: CostLineReason.noPrice,
      unit: null,
    ),
  ],
);

final _members = {
  'm1': const Member(id: 'm1', displayName: 'A'),
  'm2': const Member(id: 'm2', displayName: 'J'),
};

void main() {
  test('a recipe with a whole cost but no servings is left out by name', () {
    final cost = sumPlannedCost(
      [_meal('e1'), _meal('e2', recipeId: 'spice', title: 'Garam Masala')],
      costFor: (id) =>
          id == 'spice' ? const RecipeCostSummary(totalCents: 400) : _cost(254),
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, 508);
    expect(cost.unpriced, ['Garam Masala']);
  });

  test('a meal costs its per-serving figure × the portions planned', () {
    final cost = sumPlannedCost(
      [_meal('e1')],
      costFor: (_) => _cost(254),
      priceFor: _noPrice,
      membersById: _members,
    );
    // Two eaters at factor 1 each.
    expect(cost.cents, 508);
    expect(cost.counted, 1);
    expect(cost.considered, 1);
    expect(cost.unpriced, isEmpty);
  });

  test('a portions override is the demand, as the macros read it', () {
    final cost = sumPlannedCost(
      [_meal('e1', portions: 3)],
      costFor: (_) => _cost(100),
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, 300);
  });

  test('a meal in a cooking bought in another week was costed there: no '
      'cost, no gap', () {
    final cost = sumPlannedCost(
      [
        _meal('e1'),
        _meal('e2', recipeId: 'r2', title: 'Dal').copyWith(cooking: 'x'),
      ],
      costFor: (id) => id == 'r1' ? _cost(100) : _unpriced,
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, 200);
    expect(cost.counted, 1);
    expect(cost.considered, 1);
    expect(cost.unpriced, isEmpty);
  });

  test('a cooking is costed once, in the week that buys it, for what it '
      'made', () {
    final sat = _meal(
      'sat',
      recipeId: 'r2',
      title: 'Dal',
    ).copyWith(cooking: 'c');
    const cookings = [
      (recipeId: 'r2', portions: 6.0, entryIds: {'sat'}),
    ];
    final household = sumPlannedCost(
      [_meal('e1'), sat],
      costFor: (id) => id == 'r1' ? _cost(100) : _cost(50),
      priceFor: _noPrice,
      membersById: _members,
      cookings: cookings,
    );
    // Its Saturday and next Thursday's pick: six portions, bought here.
    expect(household.cents, 200 + 300);
    expect(household.counted, 2);
    expect(household.considered, 2);
    // Under a lens it is the member's share of the meal, as any meal.
    expect(
      sumPlannedCost(
        [_meal('e1'), sat],
        costFor: (id) => id == 'r1' ? _cost(100) : _cost(50),
        priceFor: _noPrice,
        lensMemberId: 'm1',
        membersById: _members,
        cookings: cookings,
      ).cents,
      150,
    );
  });

  test('an unpriced recipe is out, and its lines are named', () {
    final cost = sumPlannedCost(
      [_meal('e1'), _meal('e2', recipeId: 'r2', title: 'Sliders')],
      costFor: (id) => id == 'r1' ? _cost(100) : _unpriced,
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, 200);
    expect(cost.counted, 1);
    expect(cost.considered, 2);
    expect(cost.unpriced, ['Chopped tomatoes']);
  });

  test('the same line unpriced in two recipes is one thing to fix', () {
    final cost = sumPlannedCost(
      [_meal('e1'), _meal('e2', recipeId: 'r2', title: 'Sliders')],
      costFor: (_) => _unpriced,
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, isNull);
    expect(cost.unpriced, ['Chopped tomatoes']);
  });

  test('nothing resolved is no figure at all, never a zero', () {
    final cost = sumPlannedCost(
      [_meal('e1')],
      costFor: (_) => _unpriced,
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, isNull);
    expect(cost.counted, 0);
  });

  test('an empty week has no figure and nothing to name', () {
    final cost = sumPlannedCost(
      const [],
      costFor: (_) => _cost(100),
      priceFor: _noPrice,
    );
    expect(cost.cents, isNull);
    expect(cost.unpriced, isEmpty);
    expect(cost.considered, 0);
  });

  test('a recipe this device cannot resolve is named, not skipped', () {
    final cost = sumPlannedCost(
      [_meal('e1', title: null)],
      costFor: (_) => _cost(100),
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, isNull);
    expect(cost.unpriced, ['(deleted recipe)']);
  });

  group('a bare ingredient meal', () {
    test('costs its own amount at its row’s latest price', () {
      final cost = sumPlannedCost(
        [_snack('e1')],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      // 150 g at 77¢ / 100 g, for one eater at factor 1.
      expect(cost.cents, closeTo(115.3, 0.1));
      expect(cost.counted, 1);
      expect(cost.unpriced, isEmpty);
    });

    test('a snack with only a base price costs what its row costs', () {
      final cost = sumPlannedCost(
        [_snack('e1')],
        costFor: (_) => _cost(100),
        priceFor: (id) => BasePrice(
          ingredientId: id,
          cents: 349,
          packBasisAmount: 454,
          basis: MacrosBasis.perG,
          setAt: DateTime.utc(2026, 9, 13),
        ),
        membersById: _members,
      );
      expect(cost.cents, closeTo(115.3, 0.1));
      expect(cost.unpriced, isEmpty);
    });

    test('multiplies over its eaters, exactly as a dish does', () {
      final cost = sumPlannedCost(
        [
          _snack('e1', eaters: const ['m1', 'm2']),
        ],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      expect(cost.cents, closeTo(230.6, 0.1));
    });

    test('reaches the basis the way its macros do — through the measure', () {
      final cost = sumPlannedCost(
        [
          _snack(
            'e1',
            quantity: 2,
            unit: pieces,
            measure: const Measure(id: 'm-pot', label: 'pot', amount: 170),
          ),
        ],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      // 2 × 170 g at 77¢ / 100 g.
      expect(cost.cents, closeTo(261.4, 0.1));
    });

    test('a cross-basis amount crosses only through the density', () {
      PlannedCost costed({double? density}) => sumPlannedCost(
        [_snack('e1', quantity: 100, unit: ml, densityGPerMl: density)],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      expect(costed(density: 1.03).cents, closeTo(79.2, 0.1));
      final refused = costed();
      expect(refused.cents, isNull);
      expect(refused.unpriced, ['Greek Yoghurt']);
    });

    test('a row nobody has priced is named, and takes no zero with it', () {
      final cost = sumPlannedCost(
        [_meal('e1'), _snack('e2')],
        costFor: (_) => _cost(100),
        priceFor: _noPrice,
        membersById: _members,
      );
      expect(cost.cents, 200, reason: 'the curry still counts');
      expect(cost.unpriced, ['Greek Yoghurt']);
      expect(cost.considered, 2);
    });

    test('a row this device has never synced has no path to a basis', () {
      final cost = sumPlannedCost(
        [_snack('e1', known: false)],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      expect(cost.cents, isNull);
      expect(cost.unpriced, ['Greek Yoghurt']);
    });

    test('a meal stating no amount is named, never weighed at nothing', () {
      final cost = sumPlannedCost(
        [_snack('e1', quantity: null, unit: null)],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      expect(cost.cents, isNull);
      expect(cost.unpriced, ['Greek Yoghurt']);
    });

    test('a measure that has not synced in weighs nothing yet', () {
      final cost = sumPlannedCost(
        [_snack('e1', quantity: 1, unit: pieces, measureId: 'm-gone')],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      expect(cost.cents, isNull);
      expect(cost.unpriced, ['Greek Yoghurt']);
    });

    test('a price recorded against another basis waits for a fresh one', () {
      final cost = sumPlannedCost(
        [_snack('e1', basis: MacrosBasis.perMl, quantity: 100, unit: ml)],
        costFor: (_) => _cost(100),
        priceFor: (_) => _price(),
        membersById: _members,
      );
      expect(cost.cents, isNull);
      expect(cost.unpriced, ['Greek Yoghurt']);
    });

    test('one unpriced row planned twice is one thing to go and price', () {
      final cost = sumPlannedCost(
        [_snack('e1'), _snack('e2')],
        costFor: (_) => _cost(100),
        priceFor: _noPrice,
        membersById: _members,
      );
      expect(cost.unpriced, ['Greek Yoghurt']);
    });
  });

  group('ingredientPortionCost', () {
    test('names the recipe cost’s own reasons, never one of its own', () {
      expect(
        ingredientPortionCost(_snack('e1'), null).reason,
        CostLineReason.noPrice,
      );
      expect(
        ingredientPortionCost(_snack('e1', known: false), _price()).reason,
        CostLineReason.unknownIngredient,
      );
      expect(
        ingredientPortionCost(_snack('e1', quantity: null), _price()).reason,
        CostLineReason.noAmount,
      );
      expect(
        ingredientPortionCost(
          _snack('e1', quantity: 100, unit: ml),
          _price(),
        ).reason,
        CostLineReason.needsDensity,
      );
      expect(
        ingredientPortionCost(
          _snack('e1', quantity: 2, unit: pieces),
          _price(),
        ).reason,
        CostLineReason.needsWeight,
      );
      expect(
        ingredientPortionCost(
          _snack('e1', basis: MacrosBasis.perMl, quantity: 10, unit: ml),
          _price(),
        ).reason,
        CostLineReason.priceOffBasis,
      );
    });

    test('a pack of nothing prices nothing, and says so as no price', () {
      expect(
        ingredientPortionCost(_snack('e1'), _price(pack: 0)).reason,
        CostLineReason.noPrice,
      );
    });

    test('a bare count crosses through the row’s piece weight', () {
      final priced = ingredientPortionCost(
        _snack('e1', quantity: 2, unit: pieces, pieceBasisAmount: 120),
        _price(),
      );
      // 240 g at 77¢ / 100 g.
      expect(priced.cents, closeTo(184.5, 0.1));
      expect(priced.reason, isNull);
    });
  });

  test('a meal eaten out is passed over: not a cost to cook, not a gap', () {
    final cost = sumPlannedCost(
      [
        _meal('e1'),
        const PlanEntry(
          id: 'e2',
          dayOfWeek: 1,
          mealSlot: 'Lunch',
          label: 'Office lunch',
          eaterIds: ['m1'],
        ),
      ],
      costFor: (_) => _cost(100),
      priceFor: _noPrice,
      membersById: _members,
    );
    // Only the curry is counted — two eaters × 100 — and the lunch is neither
    // in the figure nor named against it, nor in the meals considered.
    expect(cost.cents, 200);
    expect(cost.unpriced, isEmpty);
    expect(cost.considered, 1);
  });

  test('nobody eating it is no demand — and no pricing gap either', () {
    final cost = sumPlannedCost(
      [_meal('e1', eaters: const [])],
      costFor: (_) => _cost(100),
      priceFor: _noPrice,
      membersById: _members,
    );
    expect(cost.cents, isNull);
    expect(cost.unpriced, isEmpty);
    expect(cost.considered, 1);
    expect(cost.counted, 0);
  });

  group('under a lens', () {
    test("somebody else's meal is out of scope, not excluded", () {
      final cost = sumPlannedCost(
        [
          _meal('e1', eaters: const ['m2']),
        ],
        costFor: (_) => _cost(100),
        priceFor: _noPrice,
        lensMemberId: 'm1',
        membersById: _members,
      );
      expect(cost.considered, 0);
      expect(cost.cents, isNull);
    });

    test('a lens pays its own share, the way it eats its own macros', () {
      final cost = sumPlannedCost(
        [_meal('e1')],
        costFor: (_) => _cost(100),
        priceFor: _noPrice,
        lensMemberId: 'm1',
        membersById: _members,
      );
      expect(cost.cents, 100);
    });
  });

  group('batches made ahead', () {
    const recipe = RecipeCostSummary(totalCents: 300);
    ({double portions, List<JarUse> uses}) jar({
      double? batches = 0.5,
      String lineId = 'li-spice',
      String? via,
    }) => (
      portions: 4,
      uses: [
        JarUse(
          recipeId: 'spice',
          title: 'Garam Masala',
          madeOn: DateTime(2026, 9, 6),
          lineId: lineId,
          batches: batches,
          via: via,
        ),
      ],
    );

    PlannedCost week(
      Map<String, RecipeCostSummary> costs, {
      List<PlanEntry>? meals,
      List<AheadBatch> made = const [],
      Map<String, ({double portions, List<JarUse> uses})> jars = const {},
      List<({String recipeId, double portions, Set<String> entryIds})>
          cookings =
          const [],
      String? lens,
    }) => sumPlannedCost(
      meals ?? [_meal('e1')],
      costFor: (id) => costs[id],
      priceFor: _noPrice,
      membersById: _members,
      madeAhead: made,
      fromJars: jars,
      cookings: cookings,
      lensMemberId: lens,
    );

    const made = [
      (
        recipeId: 'spice',
        title: 'Garam Masala',
        batches: 2.0,
        uses: <JarUse>[],
      ),
    ];

    test('cost their week once, whole, and are not a meal', () {
      final cost = week({'spice': recipe}, meals: const [], made: made);
      expect(cost.cents, 600);
      expect((cost.counted, cost.considered), (0, 0));
    });

    test('leave out what they take from a jar themselves', () {
      final paste = [
        (
          recipeId: 'paste',
          title: 'Curry Paste',
          batches: 2.0,
          uses: jar().uses,
        ),
      ];
      // Two batches of paste at 500¢, and half a 300¢ batch of spice paid for.
      expect(
        week(
          {'paste': const RecipeCostSummary(totalCents: 500), 'spice': recipe},
          meals: const [],
          made: paste,
        ).cents,
        850,
      );
    });

    test('are nobody’s share', () {
      final cost = week(
        {'spice': recipe},
        meals: const [],
        made: made,
        lens: 'm1',
      );
      expect(cost.cents, isNull);
    });

    test('that nothing can price are named', () {
      expect(week(const {}, meals: const [], made: made).unpriced, [
        'Garam Masala',
      ]);
      expect(week({'spice': _unpriced}, meals: const [], made: made).unpriced, [
        'Chopped tomatoes',
      ]);
    });

    test('a dish using one is not charged for it again', () {
      final without = week({'r1': _cost(254), 'spice': recipe});
      final withJar = week(
        {'r1': _cost(254), 'spice': recipe},
        jars: {'e1': jar()},
      );
      // Half a 300¢ batch over the four portions it was cooked for.
      final portions = without.cents! / 254;
      expect(
        without.cents! - withJar.cents!,
        closeTo(300 * 0.5 / 4 * portions, 1e-9),
      );
    });

    test('nor is a cooking bought this week', () {
      final cost = week(
        {'r1': _cost(254), 'spice': recipe},
        meals: [_meal('e1').copyWith(cooking: 'c1')],
        cookings: [
          (recipeId: 'r1', portions: 4, entryIds: {'e1'}),
        ],
        jars: {'e1': jar()},
      );
      expect(cost.cents, closeTo(254 * 4 - 150, 1e-9));
    });

    test('a dish short of a price only on the jar’s line is priced', () {
      const short = RecipeCostSummary(
        pricedCents: 800,
        pricedPerServingCents: 200,
        unpriced: [
          (
            lineId: 'li-spice',
            name: 'Garam Masala',
            reason: CostLineReason.subRecipeUnpriced,
            unit: null,
          ),
        ],
      );
      final cost = week(
        {'r1': short, 'spice': _unpriced},
        jars: {'e1': jar(batches: null)},
      );
      expect(cost.cents, isNotNull);
      expect(cost.unpriced, isEmpty);
      expect(cost.counted, 1);
      // Any other line still keeps it out.
      final other = week(
        {'r1': short, 'spice': _unpriced},
        jars: {'e1': jar(lineId: 'li-2')},
      );
      expect(other.cents, isNull);
    });
  });

  group('a feast is one meal', () {
    PlanEntry dish(String id, String recipeId, {String feast = 'f1'}) =>
        _meal(id, recipeId: recipeId).copyWith(feastId: feast);

    test('considered and counted once, however many dishes', () {
      final cost = sumPlannedCost(
        [dish('d1', 'r1'), dish('d2', 'r2'), dish('d3', 'r3'), _meal('e1')],
        costFor: (_) => _cost(100),
        priceFor: _noPrice,
        membersById: _members,
      );
      expect(cost.cents, 800, reason: 'every dish still costs');
      expect(cost.counted, 2);
      expect(cost.considered, 2);
    });

    test('counted only when every dish is priced', () {
      final cost = sumPlannedCost(
        [dish('d1', 'r1'), dish('d2', 'r2')],
        costFor: (id) => id == 'r1' ? _cost(100) : _unpriced,
        priceFor: _noPrice,
        membersById: _members,
      );
      expect(cost.cents, 200, reason: 'the priced dish still adds');
      expect(cost.counted, 0);
      expect(cost.considered, 1);
      expect(cost.unpriced, ['Chopped tomatoes']);
    });

    test('two feasts are two meals', () {
      final cost = sumPlannedCost(
        [dish('d1', 'r1'), dish('d2', 'r2', feast: 'f2')],
        costFor: (_) => _cost(100),
        priceFor: _noPrice,
        membersById: _members,
      );
      expect(cost.counted, 2);
      expect(cost.considered, 2);
    });
  });
}
