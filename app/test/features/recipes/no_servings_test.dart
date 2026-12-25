/// A recipe that does not say what it serves (exec plan 0075): counted in
/// batches, its figures stated per what it makes, and never read as serving
/// one.
library;

import 'package:ansi/core/units/macros.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/ingredients/domain/price.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:ansi/features/recipes/domain/figure_basis.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:ansi/features/recipes/domain/recipe_cost.dart';
import 'package:ansi/features/recipes/domain/recipe_macros.dart';
import 'package:ansi/features/recipes/domain/scaling.dart';
import 'package:ansi/features/recipes/presentation/component_format.dart';
import 'package:flutter_test/flutter_test.dart';

const _makes80g = [(qty: 80.0, unit: g)];

const _spiceLine = LineItem(
  id: 'l-cumin',
  ingredientId: 'cumin',
  ingredientName: 'Cumin',
  unit: g,
  quantity: 80,
);

const _spice = Recipe(
  id: 'spice',
  title: 'Garam Masala',
  servingsBase: null,
  yieldQty: 80,
  yieldUnit: g,
  groups: [
    IngredientGroup(id: 'g', items: [_spiceLine]),
  ],
);

IngredientNutrition _cumin(String _) => (
  macros: const Macros(kcal: 400, protein: 20, carb: 40, fat: 10),
  basis: MacrosBasis.perG,
  densityGPerMl: null,
  pieceBasisAmount: null,
);

void main() {
  group('scaling', () {
    test('counts batches, from one', () {
      expect(writtenCountOf(_spice), 1);
      expect(scaleFactorFor(_spice, 2.5), 2.5);
      expect(scaleGroups(_spice, 2).single.items.single.quantity, 160);
    });

    test('says batches, and servings where the recipe says them', () {
      expect(scaleWord(_spice, 1), '1 batch');
      expect(scaleWord(_spice, 2.5), '2½ batches');
      expect(scaleWord(_spice.copyWith(servingsBase: 4), 4), '4 servings');
    });

    test('a typed amount is batches, or measured against what one makes', () {
      expect(batchesFromText('2', _makes80g), 2);
      expect(batchesFromText('1 1/2', _makes80g), 1.5);
      expect(batchesFromText('160 g', _makes80g), 2);
      expect(batchesFromText('160g', _makes80g), 2);
      expect(batchesFromText('0.2 kg', _makes80g), closeTo(2.5, 1e-9));
    });

    test('and one it cannot answer is refused', () {
      for (final junk in ['', 'lots', '0', '-1', '2 cups', '3 blob', '5000']) {
        expect(batchesFromText(junk, _makes80g), isNull, reason: junk);
      }
      expect(batchesFromText('160 g', const []), isNull);
    });
  });

  group('the basis figures are stated for', () {
    String per(double? servings, List<YieldDenomination> yields) =>
        figureBasisOf(servingsBase: servings, yields: yields).per;

    test('a serving, whenever the recipe says servings', () {
      expect(per(4, _makes80g), 'per serving');
    });

    test('100 g for any stated weight, first or second', () {
      expect(per(null, _makes80g), 'per 100 g');
      expect(per(null, const [(qty: 1.0, unit: kg)]), 'per 100 g');
      expect(
        per(null, const [(qty: 8.0, unit: tbsp), (qty: 80.0, unit: g)]),
        'per 100 g',
      );
    });

    test('100 ml, or one of the spoon, cup or piece it says', () {
      expect(per(null, const [(qty: 500.0, unit: ml)]), 'per 100 ml');
      expect(per(null, const [(qty: 8.0, unit: tbsp)]), 'per tbsp');
      expect(per(null, const [(qty: 2.0, unit: cup)]), 'per cup');
    });

    test('the whole batch when it says nothing', () {
      expect(per(null, const []), 'whole batch');
    });
  });

  group('macros and cost', () {
    RecipeMacroSummary macros(double? servings) => summarizeRecipeMacros(
      servingsBase: servings,
      lines: const [_spiceLine],
      nutritionOf: _cumin,
    );
    RecipeCostSummary cost(double? servings) => summarizeRecipeCost(
      servingsBase: servings,
      lines: const [_spiceLine],
      pricingOf: (_) => (
        row: (
          basis: MacrosBasis.perG,
          densityGPerMl: null,
          pieceBasisAmount: null,
        ),
        price: PriceObservation(
          lineId: 'rl',
          receiptId: 'r',
          cents: 500,
          packBasisAmount: 100,
          basis: MacrosBasis.perG,
          store: 'S',
          purchasedAt: DateTime.utc(2026, 9),
        ),
      ),
    );

    test('are whole for the batch, with no serving invented', () {
      final m = macros(null);
      expect(m.incomplete, isFalse);
      expect(m.perServing, isNull);
      expect(m.perBatch!.kcal, 320);
      final c = cost(null);
      expect(c.incomplete, isFalse);
      expect(c.perServingCents, isNull);
      expect(c.totalCents, 400);
    });

    test('read per 100 g of what it makes', () {
      final basis = _spice.figureBasis;
      expect(basis.macrosOf(macros(null))!.kcal, 400);
      expect(basis.centsOf(cost(null)), 500);
    });

    test('a recipe that serves four is untouched', () {
      expect(FigureBasis.serving.macrosOf(macros(4))!.kcal, 80);
      expect(FigureBasis.serving.centsOf(cost(4)), 100);
    });

    test('used in another recipe, its share of the batch joins the total', () {
      final parent = summarizeRecipeMacros(
        servingsBase: 2,
        lines: const [
          LineItem(
            id: 'c',
            ingredientName: 'Garam Masala',
            subRecipeId: 'spice',
            unit: g,
            quantity: 20,
          ),
        ],
        nutritionOf: _cumin,
        subRecipeOf: (_) => (
          servingsBase: null,
          yields: _makes80g,
          lines: const [_spiceLine],
          measures: const [],
        ),
      );
      // A quarter of the batch's 320 kcal, over two servings.
      expect(parent.perServing!.kcal, 40);
    });
  });

  test('a row says how big it is by servings, else by what it makes', () {
    expect(recipeSizeText(4, _makes80g), 'serves 4');
    expect(recipeSizeText(null, _makes80g), 'makes 80 g');
    expect(recipeSizeText(null, const []), isNull);
  });
}
