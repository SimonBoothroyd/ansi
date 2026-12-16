/// A meal's breakdowns: a hit makes no model call, a miss is fetched, checked
/// and cached, a refused or unusable answer is never cached, and the misses
/// go out a few at a time.
library;

import 'dart:async';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/domain/feast_breakdown_key.dart';
import 'package:ansi/features/feast/domain/feast_breakdown_repository.dart';
import 'package:ansi/features/feast/domain/feast_breakdowns.dart';
import 'package:ansi/features/feast/domain/feast_recipe_payload.dart';
import 'package:ansi/features/feast/domain/feast_relay.dart';
import 'package:ansi/features/recipes/domain/method_step.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

/// The cache, in memory, written once per key as the real one is.
class _MemoryCache implements FeastBreakdownRepository {
  final rows = <String, FeastBreakdownEntry>{};

  @override
  Future<Map<String, Object?>?> find(String key) async => rows[key]?.breakdown;

  @override
  Future<void> store(FeastBreakdownEntry entry) async =>
      rows.putIfAbsent(entry.key, () => entry);
}

/// The function: answers each recipe with [answer], counting the calls and
/// the most in flight at once. With [hold] set, each call waits on it.
class _FakeRelay implements FeastRelay {
  _FakeRelay(this.answer);

  final FutureOr<FeastBreakdownReply> Function(Map<String, Object?> recipe)
  answer;
  final sent = <String>[];
  Completer<void>? hold;
  var _inFlight = 0;
  int mostInFlight = 0;

  @override
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe) async {
    sent.add(recipe['dish']! as String);
    _inFlight++;
    if (_inFlight > mostInFlight) mostInFlight = _inFlight;
    try {
      await hold?.future;
      return await answer(recipe);
    } finally {
      _inFlight--;
    }
  }

  @override
  Future<FeastCollateReply> collate(
    List<Map<String, Object?>> messages, {
    required int round,
  }) => throw UnimplementedError();
}

/// A breakdown that covers all [recipe]'s work in one task.
FeastBreakdownReply _good(Map<String, Object?> recipe) => (
  breakdown: {
    'dish': recipe['dish'],
    'tasks': [
      {
        'id': '${recipe['dish']}-1',
        'label': 'Do it all',
        'kind': 'hands',
        'minutes_low': 5,
        'minutes_high': 10,
        'place': 'none',
        'temp_c': null,
        'after': <String>[],
        'sources': recipe['required_sources'],
        'holds_minutes': null,
        'prep': false,
        'timer': null,
      },
    ],
  },
  stopReason: 'end_turn',
  usage: const <String, Object?>{},
);

Recipe _recipe(String title, {String note = 'chopped'}) => Recipe(
  id: 'id-$title',
  title: title,
  servingsBase: 4,
  groups: [
    IngredientGroup(
      id: 'g-$title',
      items: [
        LineItem(
          id: 'l-$title',
          ingredientName: 'Onion',
          quantity: 1,
          unit: pieces,
          note: note,
        ),
      ],
    ),
  ],
  methodSteps: const [
    MethodStep(tokens: [MethodText(s: 'Cook it.')]),
  ],
);

FeastMealRecipe _at(Recipe recipe, [double servings = 4]) =>
    (recipe: recipe, servings: servings);

void main() {
  test(
    'a miss is fetched, checked and cached; the next meal reads it',
    () async {
      final cache = _MemoryCache();
      final relay = _FakeRelay(_good);
      final service = FeastBreakdowns(cache: cache, relay: relay);

      final first = await service.forMeal([_at(_recipe('Gravy'))]);
      final ready = first.single as FeastBreakdownReady;
      expect(ready.cached, isFalse);
      expect(ready.breakdown.dish, 'gravy');
      expect(relay.sent, ['gravy']);

      final entry = cache.rows.values.single;
      final payload = feastRecipePayload(_recipe('Gravy'), servings: 4);
      expect(entry.key, feastBreakdownKey(payload));
      expect(entry.recipeId, 'id-Gravy');
      expect(entry.servings, 4);
      expect(entry.schemaVersion, feastBreakdownSchemaVersion);
      expect(entry.model, feastModelPin);

      final again = await service.forMeal([_at(_recipe('Gravy'))]);
      expect((again.single as FeastBreakdownReady).cached, isTrue);
      expect(relay.sent, ['gravy'], reason: 'a hit makes no model call');
    },
  );

  test('an edited recipe, or other servings, misses', () async {
    final cache = _MemoryCache();
    final relay = _FakeRelay(_good);
    final service = FeastBreakdowns(cache: cache, relay: relay);
    await service.forMeal([_at(_recipe('Gravy'))]);
    await service.forMeal([_at(_recipe('Gravy', note: 'sliced'))]);
    await service.forMeal([_at(_recipe('Gravy'), 6)]);
    expect(relay.sent, ['gravy', 'gravy', 'gravy']);
    expect(cache.rows, hasLength(3));
  });

  test('a refusal is not cached, and the next try asks again', () async {
    final cache = _MemoryCache();
    final relay = _FakeRelay(
      (_) => (
        breakdown: null,
        stopReason: 'refusal',
        usage: const <String, Object?>{},
      ),
    );
    final service = FeastBreakdowns(cache: cache, relay: relay);
    final result = await service.forMeal([_at(_recipe('Gravy'))]);
    expect(
      (result.single as FeastBreakdownMissing).reason,
      'Claude declined to break down Gravy.',
    );
    expect(cache.rows, isEmpty);
    await service.forMeal([_at(_recipe('Gravy'))]);
    expect(relay.sent, hasLength(2));
  });

  test('an answer that misses its recipe is not cached', () async {
    final cache = _MemoryCache();
    final relay = _FakeRelay((recipe) {
      final good = _good(recipe).breakdown!;
      final task = (good['tasks']! as List).single as Map<String, Object?>;
      task['sources'] = ['step:gravy.1'];
      return (
        breakdown: good,
        stopReason: 'end_turn',
        usage: const <String, Object?>{},
      );
    });
    final service = FeastBreakdowns(cache: cache, relay: relay);
    final result = await service.forMeal([_at(_recipe('Gravy'))]);
    expect(
      (result.single as FeastBreakdownMissing).reason,
      'The breakdown of Gravy missed the recipe. No task covers line:l-Gravy.',
    );
    expect(cache.rows, isEmpty);
  });

  test('an answer that cannot be read is not cached', () async {
    final cache = _MemoryCache();
    final relay = _FakeRelay(
      (_) => (
        breakdown: {'dish': 'gravy'},
        stopReason: 'end_turn',
        usage: const <String, Object?>{},
      ),
    );
    final result = await FeastBreakdowns(
      cache: cache,
      relay: relay,
    ).forMeal([_at(_recipe('Gravy'))]);
    expect(
      (result.single as FeastBreakdownMissing).reason,
      contains('could not be read: breakdown.tasks'),
    );
    expect(cache.rows, isEmpty);
  });

  test("a failed call is that recipe's, with the error kept", () async {
    const noKey = FeastException('no key', code: 'no_key');
    final relay = _FakeRelay(
      (recipe) => recipe['dish'] == 'gravy' ? throw noKey : _good(recipe),
    );
    final result = await FeastBreakdowns(
      cache: _MemoryCache(),
      relay: relay,
    ).forMeal([_at(_recipe('Gravy')), _at(_recipe('Stuffing'))]);
    final missing = result.first as FeastBreakdownMissing;
    expect(missing.error, noKey);
    expect(missing.reason, 'no key');
    expect(result.last, isA<FeastBreakdownReady>());
  });

  test('a cached breakdown that no longer passes is asked for again', () async {
    final cache = _MemoryCache();
    final payload = feastRecipePayload(_recipe('Gravy'), servings: 4);
    cache.rows[feastBreakdownKey(payload)] = (
      key: feastBreakdownKey(payload),
      recipeId: 'id-Gravy',
      servings: 4,
      schemaVersion: feastBreakdownSchemaVersion,
      model: feastModelPin,
      breakdown: {'dish': 'gravy', 'tasks': <Object?>[]},
    );
    final relay = _FakeRelay(_good);
    final result = await FeastBreakdowns(
      cache: cache,
      relay: relay,
    ).forMeal([_at(_recipe('Gravy'))]);
    expect((result.single as FeastBreakdownReady).cached, isFalse);
    expect(relay.sent, ['gravy']);
  });

  test(
    'the misses go out a few at a time, each recipe once, in order',
    () async {
      final relay = _FakeRelay(_good)..hold = Completer<void>();
      final titles = [
        'Nut Roast',
        'Yorkshires',
        'Stuffing',
        'Roasties',
        'Gravy',
      ];
      final meal = [
        for (final t in titles) _at(_recipe(t)),
        _at(_recipe('Gravy')), // on the meal twice
      ];
      final pending = FeastBreakdowns(
        cache: _MemoryCache(),
        relay: relay,
      ).forMeal(meal);
      await pumpEventQueue();
      expect(relay.sent, hasLength(feastBreakdownParallel));
      relay.hold!.complete();
      final results = await pending;
      expect(relay.mostInFlight, feastBreakdownParallel);
      expect(relay.sent, hasLength(5), reason: 'the second Gravy is the first');
      expect(
        [for (final r in results) (r as FeastBreakdownReady).breakdown.dish],
        ['nut-roast', 'yorkshires', 'stuffing', 'roasties', 'gravy', 'gravy'],
      );
    },
  );
}
