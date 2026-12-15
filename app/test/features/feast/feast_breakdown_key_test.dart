/// The breakdown cache's key: stable for one recipe at one servings under one
/// schema and model, and different when any of the four changes. And the
/// model pin and schema version, which the key carries, held to the
/// TypeScript they mirror.
library;

import 'dart:io';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/domain/feast_breakdown_key.dart';
import 'package:ansi/features/feast/domain/feast_recipe_payload.dart';
import 'package:ansi/features/recipes/domain/method_step.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

const _roast = Recipe(
  id: 'r1',
  title: 'Roasties',
  servingsBase: 4,
  groups: [
    IngredientGroup(
      id: 'g1',
      items: [
        LineItem(
          id: 'l1',
          ingredientName: 'Potatoes',
          quantity: 1.5,
          unit: kg,
          note: 'peeled',
        ),
      ],
    ),
  ],
  methodSteps: [
    MethodStep(
      tokens: [
        MethodText(s: 'Roast for '),
        MethodTimer(lowSeconds: 2700, highSeconds: 3000),
      ],
    ),
  ],
);

String _key(Recipe recipe, {double servings = 6}) =>
    feastBreakdownKey(feastRecipePayload(recipe, servings: servings));

/// The first `<name> = <value>` in a TypeScript file, as written.
String _tsConstant(String path, String name) {
  final source = File(path).readAsStringSync();
  final m = RegExp(
    'export const $name(?:: \\w+)? = ([^;]+);',
  ).firstMatch(source);
  expect(m, isNotNull, reason: '$name moved out of $path');
  return m!.group(1)!.trim();
}

void main() {
  test('one recipe at one servings is one key, every time', () {
    final key = _key(_roast);
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(_key(_roast), key);
    // Built again from scratch, maps and all.
    expect(_key(_roast.copyWith()), key);
  });

  test('the key does not care what order a map was built in', () {
    expect(
      feastCanonicalJson({
        'b': 1.0,
        'a': [
          {'y': 2, 'x': 0.5},
        ],
      }),
      '{"a":[{"x":0.5,"y":2}],"b":1}',
    );
  });

  group('anything that changes the answer misses the cache', () {
    final key = _key(_roast);

    test('an edited line', () {
      final edited = _roast.copyWith(
        groups: [
          _roast.groups.single.copyWith(
            items: [
              _roast.groups.single.items.single.copyWith(note: 'unpeeled'),
            ],
          ),
        ],
      );
      expect(_key(edited), isNot(key));
    });

    test('an edited step', () {
      final edited = _roast.copyWith(
        methodSteps: const [
          MethodStep(
            tokens: [
              MethodText(s: 'Roast for '),
              MethodTimer(lowSeconds: 3000, highSeconds: 3600),
            ],
          ),
        ],
      );
      expect(_key(edited), isNot(key));
    });

    test('a new title', () {
      expect(_key(_roast.copyWith(title: 'Roast Potatoes')), isNot(key));
    });

    test('other servings', () {
      expect(_key(_roast, servings: 8), isNot(key));
    });

    test('a new schema version', () {
      final payload = feastRecipePayload(_roast, servings: 6);
      expect(
        feastBreakdownKey(
          payload,
          schemaVersion: feastBreakdownSchemaVersion + 1,
        ),
        isNot(key),
      );
    });

    test('a new model pin', () {
      final payload = feastRecipePayload(_roast, servings: 6);
      expect(
        feastBreakdownKey(payload, model: 'claude-sonnet-5-5'),
        isNot(key),
      );
    });
  });

  test('a recipe id is not in the key: what was read is', () {
    expect(_key(_roast.copyWith(id: 'r2')), _key(_roast));
  });

  group('the mirrors of the function', () {
    test('the model pin is CLAUDE_FEAST_MODEL', () {
      expect(
        _tsConstant(
          '../supabase/functions/_shared/adapters/claude_feast.ts',
          'CLAUDE_FEAST_MODEL',
        ),
        '"$feastModelPin"',
      );
    });

    test('the schema version is FEAST_BREAKDOWN_SCHEMA_VERSION', () {
      expect(
        _tsConstant(
          '../supabase/functions/_shared/prompts/feast.ts',
          'FEAST_BREAKDOWN_SCHEMA_VERSION',
        ),
        '$feastBreakdownSchemaVersion',
      );
    });
  });
}
