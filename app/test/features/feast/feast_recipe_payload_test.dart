/// The recipe a breakdown reads, built from the app's own [Recipe].
///
/// `evals/runner/__fixtures__/feast_recipe_turn.json` holds one recipe's rows
/// and the turn the eval's builder makes of them (`feast_run.test.ts` keeps
/// the turn honest on that side). Here the same rows are read into a [Recipe]
/// the way the app reads its own, and the payload must be the turn, byte for
/// byte: a breakdown the eval measured is the breakdown the app asks for.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/domain/feast_recipe_payload.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:ansi/features/recipes/domain/method_step.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:ansi/features/recipes/domain/recipe_rows.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests run from `app/`.
const _fixturePath = '../evals/runner/__fixtures__/feast_recipe_turn.json';

/// The fixture's rows as the app's recipe repository would assemble them:
/// groups in order, each line through [lineItemOfRow], the method through
/// [stepsOfColumn].
Recipe recipeFromFixtureRows(Map<String, Object?> rows) {
  final recipeRow = (rows['recipes']! as List).single as Map<String, Object?>;
  final groups = (rows['groups']! as List).cast<Map<String, Object?>>()
    ..sort(
      (a, b) => (a['sort_order']! as int).compareTo(b['sort_order']! as int),
    );
  final lines = (rows['lines']! as List).cast<Map<String, Object?>>();
  final (plain, method) = stepsOfColumn(recipeRow['steps']);
  return Recipe(
    id: recipeRow['id']! as String,
    title: recipeRow['title']! as String,
    servingsBase: rowNumber(recipeRow['servings_base'])!,
    steps: plain,
    methodSteps: method,
    groups: [
      for (final g in groups)
        IngredientGroup(
          id: g['id']! as String,
          name: g['name'] as String?,
          items: [
            for (final l in lines)
              if (l['group_id'] == g['id'])
                lineItemOfRow({
                  ...l,
                  // The share page's `ingredient` is the app's
                  // `ingredient_name`: the vocabulary's canonical name.
                  'ingredient_name': l['ingredient'],
                }, const {}),
          ],
        ),
    ],
  );
}

void main() {
  final fixture =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, Object?>;
  final recipe = recipeFromFixtureRows(
    fixture['rows']! as Map<String, Object?>,
  );
  final servings = (fixture['servings']! as num).toDouble();

  group('the shared fixture', () {
    test('the payload is the turn the eval builds, byte for byte', () {
      final payload = feastRecipePayload(recipe, servings: servings);
      expect(jsonEncode(payload.json), jsonEncode(fixture['turn']));
    });

    test('what the payload carries beside its JSON', () {
      final payload = feastRecipePayload(recipe, servings: servings);
      final turn = fixture['turn']! as Map<String, Object?>;
      expect(payload.dish, 'crispy-roast-potatoes-creme-fraiche');
      expect(payload.recipeId, 'r-roast');
      expect(payload.servings, 4);
      expect(payload.requiredSources, turn['required_sources']);
      expect(payload.requiredSources, [
        'line:l-potato',
        'line:l-garlic',
        'line:l-chives',
        'step:crispy-roast-potatoes-creme-fraiche.1',
        'step:crispy-roast-potatoes-creme-fraiche.2',
        'timer:crispy-roast-potatoes-creme-fraiche.2.1',
        'timer:crispy-roast-potatoes-creme-fraiche.2.2',
        'step:crispy-roast-potatoes-creme-fraiche.3',
      ]);
      expect(payload.timers, {
        'crispy-roast-potatoes-creme-fraiche.2.1': const FeastTimer(
          lowSeconds: 2700,
          highSeconds: 3000,
        ),
        'crispy-roast-potatoes-creme-fraiche.2.2': const FeastTimer(
          lowSeconds: 600,
          highSeconds: 600,
        ),
      });
    });
  });

  test("the work words are the eval's, word for word", () {
    final source = File('../evals/runner/feast_case.ts').readAsStringSync();
    final block = RegExp(
      r'export const WORK_WORDS = \[([^\]]*)\]',
    ).firstMatch(source);
    expect(block, isNotNull, reason: 'WORK_WORDS moved in feast_case.ts');
    final words = [
      for (final m in RegExp('"([^"]+)"').allMatches(block!.group(1)!))
        m.group(1),
    ];
    expect(feastWorkWords, words);
  });

  group('a line note is work', () {
    test('when it names a job, as a whole word, in any case', () {
      expect(feastNoteIsWork('finely Chopped', 'g'), isTrue);
      expect(feastNoteIsWork('peeled and quartered', 'kg'), isTrue);
      expect(feastNoteIsWork('sautéed', 'g'), isTrue);
      expect(feastNoteIsWork('uncut', 'g'), isFalse);
      expect(feastNoteIsWork('fresh', 'g'), isFalse);
    });

    test('never as a swap, a seasoning to taste, or no note', () {
      expect(feastNoteIsWork('or chopped tomatoes', 'g'), isFalse);
      expect(feastNoteIsWork('freshly ground', toTaste.id), isFalse);
      expect(feastNoteIsWork('  ', 'g'), isFalse);
      expect(feastNoteIsWork(null, 'g'), isFalse);
    });
  });

  test('a dish id folds accents and drops punctuation', () {
    expect(feastDishSlug('Sage & Onion Stuffing'), 'sage-onion-stuffing');
    expect(feastDishSlug('Crème Fraîche Dip'), 'creme-fraiche-dip');
    expect(feastDishSlug('  Yorkshire Puddings! '), 'yorkshire-puddings');
    expect(feastDishSlug('Smørrebrød'), 'sm-rrebr-d');
    expect(feastDishSlug('&&'), 'dish');
  });

  test('a timer reads as the eval prints it', () {
    expect(feastTimerText(600, 600), '10 min');
    expect(feastTimerText(2700, 3000), '45 min–50 min');
    expect(feastTimerText(3600, 5400), '1 h–1 h 30 min');
    expect(feastTimerText(45, 90), '45 s–90 s');
  });

  test('a method written as plain text is one text token a step', () {
    final payload = feastRecipePayload(
      const Recipe(
        id: 'r',
        title: 'Toast',
        servingsBase: 2,
        steps: ['Toast the bread.', 'Butter it.'],
      ),
      servings: 2,
    );
    expect(payload.json['steps'], [
      {
        'key': 'toast.1',
        'text': 'Toast the bread.',
        'tokens': [
          {'t': 'text', 's': 'Toast the bread.'},
        ],
      },
      {
        'key': 'toast.2',
        'text': 'Butter it.',
        'tokens': [
          {'t': 'text', 's': 'Butter it.'},
        ],
      },
    ]);
    expect(payload.requiredSources, ['step:toast.1', 'step:toast.2']);
    expect(payload.json['scale'], 1);
  });

  test('a pinch keeps its figure; a timer and an amount are scaled and '
      'keyed', () {
    final payload = feastRecipePayload(
      const Recipe(
        id: 'r',
        title: 'Soup',
        servingsBase: 4,
        groups: [
          IngredientGroup(
            id: 'g',
            items: [
              LineItem(
                id: 'salt',
                ingredientName: 'Salt',
                quantity: 1.123456,
                unit: pinch,
              ),
              LineItem(
                id: 'stock',
                ingredientName: 'Stock',
                quantity: 1,
                unit: l,
              ),
            ],
          ),
        ],
        methodSteps: [
          MethodStep(
            tokens: [
              MethodText(s: 'Add '),
              MethodAmount(text: '1 cup', qty: 1, qtyHigh: 2, unit: 'cup'),
              MethodText(s: ' water and simmer '),
              MethodTimer(lowSeconds: 900, highSeconds: 1200),
            ],
          ),
        ],
      ),
      servings: 6,
    );
    final lines =
        ((payload.json['groups']! as List).single as Map)['lines'] as List;
    expect((lines[0] as Map)['quantity'], 1.123456);
    expect((lines[1] as Map)['quantity'], 1.5);
    final step = (payload.json['steps']! as List).single as Map;
    expect(step['text'], 'Add 1 cup water and simmer 15 min–20 min');
    expect((step['tokens'] as List)[1], {
      't': 'amount',
      'text': '1 cup',
      'qty': 1,
      'qty_high': 2,
      'unit': 'cup',
      'qty_scaled': 1.5,
      'qty_high_scaled': 3,
    });
    expect(payload.requiredSources, ['step:soup.1', 'timer:soup.1.1']);
  });
}
