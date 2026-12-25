/// The feast's form, its Scale to, the home's kitchen, and what makes a
/// saved plan out of date.
library;

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_inputs.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:ansi/features/feast/domain/feast_spend.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_form_sheet.dart';
import 'package:ansi/features/recipes/domain/line_override.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

const _roast = FeastDishPick(
  recipeId: 'r-roast',
  title: 'Nut Roast',
  servingsBase: 6,
);
const _gravy = FeastDishPick(
  recipeId: 'r-gravy',
  title: 'Easy Vegan Gravy',
  servingsBase: 4,
);

const _draft = FeastDraft(
  name: 'Christmas dinner',
  mealSlot: 'Dinner',
  eatAt: 14 * 60,
  eaterIds: ['m-ada', 'm-jun'],
  guests: 2,
  cooks: 2,
  dishes: [_roast, _gravy],
);

Recipe _recipe(String id, String title, {double onions = 1}) => Recipe(
  id: id,
  title: title,
  servingsBase: 4,
  groups: [
    IngredientGroup(
      id: 'g',
      items: [
        LineItem(
          id: '$id-onion',
          ingredientName: 'Onion',
          quantity: onions,
          unit: pieces,
        ),
      ],
    ),
  ],
  steps: const ['Cook it.'],
);

Feast _feast({
  int eatAt = 14 * 60,
  String name = 'Christmas dinner',
  String slot = 'Dinner',
  int guests = 2,
  int cooks = 1,
  String? scaleTo,
}) => Feast(
  id: 'f-1',
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: slot,
  name: name,
  eatAt: eatAt,
  eaterIds: const ['m-ada', 'm-jun'],
  guests: guests,
  cooks: cooks,
  dishes: const [
    FeastMeal(
      entryId: 'e-1',
      recipeId: 'r-roast',
      title: 'Nut Roast',
      servingsBase: 4,
    ),
    FeastMeal(
      entryId: 'e-2',
      recipeId: 'r-gravy',
      title: 'Gravy',
      servingsBase: 4,
    ),
  ],
  scaleToRecipeId: scaleTo,
);

void main() {
  group('the form', () {
    test('Scale to says the result, whole portions over or short', () {
      expect(feastScaleResult(_draft), 'Every dish is made for 4.');
      final scaled = _draft.copyWith(scaleToRecipeId: () => 'r-roast');
      expect(scaled.servings, 6);
      expect(
        feastScaleResult(scaled),
        'Every dish is made for 6, so 2 portions are left over.',
      );
      expect(feastScaleDishLabel(_roast), 'Nut Roast (serves 6)');
      expect(feastScaleEveryoneLabel(4), 'Everyone eating (4)');
      final short = scaled.copyWith(guests: 6);
      expect(
        feastScaleResult(short),
        'Every dish is made for 6, so 2 of you go without.',
      );
    });

    test('Plan the feast wakes at a name and two dishes', () {
      expect(_draft.canPlan, isTrue);
      expect(_draft.copyWith(name: '  ').canPlan, isFalse);
      expect(_draft.copyWith(dishes: [_roast]).canPlan, isFalse);
      expect(_draft.copyWith(cooks: 1).canPlan, isTrue);
    });

    test('a dish that says no servings holds the plan, and cannot be scaled '
        'to', () {
      const mincemeat = FeastDishPick(
        recipeId: 'r-mince',
        title: 'Mincemeat',
        servingsBase: null,
      );
      final draft = _draft.copyWith(dishes: [_roast, _gravy, mincemeat]);
      expect(draft.canPlan, isFalse);
      expect(draft.withoutServings, [mincemeat]);
      final scaled = draft.copyWith(scaleToRecipeId: () => 'r-mince');
      expect(scaled.servings, scaled.eating);
    });

    test('Plan again for a change the plan depends on; Done for the rest', () {
      FeastFormAction action(FeastDraft after, {bool hasPlan = true}) =>
          feastFormAction(
            initial: _draft,
            draft: after,
            isNew: false,
            hasPlan: hasPlan,
          );
      expect(action(_draft.copyWith(name: 'Xmas')), FeastFormAction.done);
      expect(action(_draft.copyWith(mealSlot: 'Lunch')), FeastFormAction.done);
      for (final changed in [
        _draft.copyWith(scaleToRecipeId: () => 'r-roast'),
        _draft.copyWith(guests: 3),
        _draft.copyWith(eaterIds: ['m-ada']),
        _draft.copyWith(eatAt: 13 * 60),
        _draft.copyWith(cooks: 1),
        _draft.copyWith(dishes: [_gravy, _roast]),
      ]) {
        expect(action(changed), FeastFormAction.planAgain);
      }
      expect(
        action(_draft.copyWith(name: 'Xmas'), hasPlan: false),
        FeastFormAction.planTheFeast,
      );
      expect(
        feastFormAction(
          initial: _draft,
          draft: _draft,
          isNew: true,
          hasPlan: false,
        ),
        FeastFormAction.planTheFeast,
      );
    });

    test('cooks are a count from 1 to 4, however the row holds them', () {
      expect(feastCooksFromRow(2), 2);
      expect(feastCooksFromRow(0), 1);
      expect(feastCooksFromRow(9), 4);
      expect(feastCooksFromRow(null), 1);
      expect(feastCooksFromRow('3'), 3);
      expect(feastCooksFromRow('[{"member_id": "m-ada"}, {"name": "Mum"}]'), 2);
      expect(feastCooksFromRow('[]'), 1);
      expect(feastCooksFromRow('not json'), 1);
    });

    test('a setup reads its cooks as a count, or a list as its length', () {
      Map<String, Object?> setup(Object? cooks) => {
        'serve_at': '14:00',
        'kitchen': {'ovens': <Object?>[], 'hob_rings': 2},
        'cooks': cooks,
        'dishes': <Object?>[],
      };
      expect(FeastSetup.fromJson(setup(3)).cooks, 3);
      expect(FeastSetup.fromJson(setup(3)).toJson()['cooks'], 3);
      expect(
        FeastSetup.fromJson(
          setup([
            {'id': 'a', 'name': 'Ada'},
            {'id': 'b', 'name': 'Mum'},
          ]),
        ).cooks,
        2,
      );
      expect(FeastSetup.fromJson(setup(<Object?>[])).cooks, 1);
      expect(() => FeastSetup.fromJson(setup(0)), throwsFormatException);
      expect(() => FeastSetup.fromJson(setup(5)), throwsFormatException);
      expect(() => FeastSetup.fromJson(setup('two')), throwsFormatException);
    });
  });

  group('the kitchen', () {
    test('the oven is its sheet places; the rings are summed', () {
      const k = HomeKitchen(
        ovens: [HomeOven(sheets: 2)],
        small: 1,
        medium: 2,
        large: 2,
      );
      final setup = k.toSetup();
      expect(setup.ovens.single.id, 'oven');
      expect(setup.ovens.single.shelves, 4);
      expect(setup.hobRings, 5);
      expect(k.describe(), '1 oven, 2 shelves, 5 rings');
      expect(HomeKitchen.tryParse(k.toJson()), k);
      expect(HomeKitchen.tryParse('not json'), isNull);
    });

    test('a second oven copies the first, with its own id', () {
      final two = const HomeKitchen().withOvens(2);
      expect(two.ovens, hasLength(2));
      expect(two.toSetup().ovens.map((o) => o.id).toSet(), hasLength(2));
    });

    test('an oven comes out by its place; the last one stays', () {
      const k = HomeKitchen(
        ovens: [HomeOven(shelves: 3), HomeOven(), HomeOven(sheets: 2)],
      );
      expect(k.withoutOven(1).ovens, const [
        HomeOven(shelves: 3),
        HomeOven(sheets: 2),
      ]);
      expect(const HomeKitchen().withoutOven(0), const HomeKitchen());
      expect(k.withoutOven(5), k);
    });
  });

  group('out of date', () {
    final recipes = {
      'r-roast': _recipe('r-roast', 'Nut Roast'),
      'r-gravy': _recipe('r-gravy', 'Gravy'),
    };
    const kitchen = HomeKitchen.firstGuess;

    String fp(
      Feast feast, {
      HomeKitchen k = kitchen,
      Map<String, Recipe>? r,
      Map<String, List<LineOverride>> overrides = const {},
    }) => feastFingerprintFor(
      feast: feast,
      kitchen: k,
      recipes: r ?? recipes,
      overrides: overrides,
    );

    final base = fp(_feast());

    test('the name and the slot leave a plan current', () {
      expect(fp(_feast(name: 'Xmas', slot: 'Lunch')), base);
    });

    test('the time, the cooks, the servings and the kitchen move it', () {
      expect(fp(_feast(eatAt: 13 * 60)), isNot(base));
      expect(fp(_feast(cooks: 2)), isNot(base));
      expect(fp(_feast(guests: 3)), isNot(base));
      expect(fp(_feast(), k: kitchen.copyWith(large: 3)), isNot(base));
    });

    test('a recipe edited, or changed for this week, moves it', () {
      expect(
        fp(
          _feast(),
          r: {...recipes, 'r-gravy': _recipe('r-gravy', 'Gravy', onions: 2)},
        ),
        isNot(base),
      );
      expect(
        fp(
          _feast(),
          overrides: {
            'r-gravy': const [
              LineOverride(
                action: LineOverrideAction.exclude,
                recipeLineItemId: 'r-gravy-onion',
              ),
            ],
          },
        ),
        isNot(base),
      );
    });
  });

  test('spend reads to the cent, and a fraction of a cent as under one', () {
    expect(formatFeastSpend(0.9449), r'$0.94');
    expect(formatFeastSpend(0.001), r'under $0.01');
    expect(formatFeastSpend(0), r'$0.00');
  });
}
