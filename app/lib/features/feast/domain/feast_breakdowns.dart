/// Each recipe of a meal broken down, from the cache where it can be. Pure
/// Dart.
///
/// A breakdown costs a model call, so it is cached for the household on what
/// it was read from (`feast_breakdown_key.dart`). [FeastBreakdowns.forMeal]
/// looks every recipe up, asks the `feast` function for the ones it misses,
/// a few at a time, and keeps each answer that passes its checks. A refused
/// or unusable answer is never cached, so the next try asks again.
library;

import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../../recipes/domain/recipe.dart';
import 'feast_breakdown.dart';
import 'feast_breakdown_key.dart';
import 'feast_breakdown_repository.dart';
import 'feast_recipe_payload.dart';
import 'feast_relay.dart';

/// How many breakdowns are asked for at once: a Christmas dinner's five go
/// out in two waves, and no household's key meets a burst of them.
const feastBreakdownParallel = 3;

/// One recipe of the meal, at the servings it is cooked at.
typedef FeastMealRecipe = ({Recipe recipe, double servings});

/// What became of one recipe's breakdown.
@immutable
sealed class FeastBreakdownResult {
  const FeastBreakdownResult(this.recipe);

  /// The recipe as it was sent, or would have been.
  final FeastRecipePayload recipe;
}

/// A breakdown to plan from.
final class FeastBreakdownReady extends FeastBreakdownResult {
  const FeastBreakdownReady(
    super.recipe,
    this.breakdown, {
    required this.json,
    required this.cached,
    this.usage = const {},
  });

  final FeastBreakdown breakdown;

  /// The breakdown as the model wrote it, which is what the collation is
  /// sent.
  final Map<String, Object?> json;

  /// Read from the household's cache, with no model call.
  final bool cached;

  /// What the call cost; empty when it was cached.
  final Map<String, Object?> usage;
}

/// No breakdown: the model declined, its answer failed the checks, or the
/// call failed. [error] is what the call threw, if it threw.
final class FeastBreakdownMissing extends FeastBreakdownResult {
  const FeastBreakdownMissing(
    super.recipe,
    this.reason, {
    this.error,
    this.usage = const {},
  });

  final String reason;
  final Object? error;

  /// What the call cost, when it was made and answered.
  final Map<String, Object?> usage;
}

class FeastBreakdowns {
  const FeastBreakdowns({
    required FeastBreakdownRepository cache,
    required FeastRelay relay,
    int parallel = feastBreakdownParallel,
  }) : _cache = cache,
       _relay = relay,
       _parallel = parallel;

  final FeastBreakdownRepository _cache;
  final FeastRelay _relay;
  final int _parallel;

  /// Every recipe of [recipes] broken down, in their order. A recipe the
  /// meal holds twice at the same servings is asked about once.
  Future<List<FeastBreakdownResult>> forMeal(List<FeastMealRecipe> recipes) =>
      forPayloads([
        for (final r in recipes)
          feastRecipePayload(r.recipe, servings: r.servings),
      ]);

  /// [forMeal] over payloads already built (the recipes as the week cooks
  /// them). [onResult] hears each one as it is settled, by its index in
  /// [payloads], the cached ones first, so a screen can tick them off.
  Future<List<FeastBreakdownResult>> forPayloads(
    List<FeastRecipePayload> payloads, {
    void Function(int index, FeastBreakdownResult result)? onResult,
  }) async {
    void tell(String key, FeastBreakdownResult result) {
      if (onResult == null) return;
      for (final (i, p) in payloads.indexed) {
        if (feastBreakdownKey(p) == key) onResult(i, result);
      }
    }

    final byKey = <String, FeastRecipePayload>{
      for (final p in payloads) feastBreakdownKey(p): p,
    };

    final results = <String, FeastBreakdownResult>{};
    final misses = <String>[];
    for (final MapEntry(:key, value: payload) in byKey.entries) {
      final stored = await _cache.find(key);
      final cached = stored == null ? null : _usable(stored, payload);
      if (cached == null) {
        misses.add(key);
      } else {
        tell(
          key,
          results[key] = FeastBreakdownReady(
            payload,
            cached,
            json: stored!,
            cached: true,
          ),
        );
      }
    }

    var next = 0;
    Future<void> worker() async {
      while (next < misses.length) {
        final key = misses[next++];
        tell(key, results[key] = await _fetch(key, byKey[key]!));
      }
    }

    await Future.wait([
      for (var i = 0; i < math.min(_parallel, misses.length); i++) worker(),
    ]);
    return [for (final p in payloads) results[feastBreakdownKey(p)]!];
  }

  Future<FeastBreakdownResult> _fetch(
    String key,
    FeastRecipePayload payload,
  ) async {
    final title = payload.json['title'];
    final FeastBreakdownReply reply;
    try {
      reply = await _relay.breakdown(payload.json);
    } on Object catch (e) {
      return FeastBreakdownMissing(payload, e.toString(), error: e);
    }
    final json = reply.breakdown;
    if (json == null) {
      return FeastBreakdownMissing(
        payload,
        'Claude declined to break down $title.',
        usage: reply.usage,
      );
    }
    final FeastBreakdown breakdown;
    try {
      breakdown = FeastBreakdown.fromJson(json);
    } on FormatException catch (e) {
      return FeastBreakdownMissing(
        payload,
        'The breakdown of $title could not be read: ${e.message}',
        usage: reply.usage,
      );
    }
    final problems = feastBreakdownProblems(
      breakdown,
      dish: payload.dish,
      requiredSources: payload.requiredSources,
    );
    if (problems.isNotEmpty) {
      return FeastBreakdownMissing(
        payload,
        'The breakdown of $title missed the recipe. ${problems.first}',
        usage: reply.usage,
      );
    }
    await _cache.store((
      key: key,
      recipeId: payload.recipeId,
      servings: payload.servings,
      schemaVersion: feastBreakdownSchemaVersion,
      model: feastModelPin,
      breakdown: json,
    ));
    return FeastBreakdownReady(
      payload,
      breakdown,
      json: json,
      cached: false,
      usage: reply.usage,
    );
  }

  /// A cached breakdown read and checked again, or null when it no longer
  /// passes: it is asked for afresh rather than planned from. The fresh one
  /// is not cached over it (a key is written once), so checks that tighten
  /// come with a new schema version, which is a new key.
  FeastBreakdown? _usable(
    Map<String, Object?> stored,
    FeastRecipePayload payload,
  ) {
    try {
      final breakdown = FeastBreakdown.fromJson(stored);
      return feastBreakdownProblems(
            breakdown,
            dish: payload.dish,
            requiredSources: payload.requiredSources,
          ).isEmpty
          ? breakdown
          : null;
    } on FormatException {
      return null;
    }
  }
}
