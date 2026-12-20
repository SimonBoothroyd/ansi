/// What a feast is planned from, built from the feast, the home and the
/// recipes as the week cooks them. Pure Dart.
///
/// - [feastRecipeAsThisWeek]: a recipe with this week's line changes applied,
///   so the breakdown reads the meal as the Week has it, and a changed line
///   is a different payload (and misses the breakdown cache).
/// - [feastSetupFor]: the whole setup, sent up front: the kitchen from the
///   home, how many are cooking and the time to eat from the feast,
///   the dishes, and the work the recipes ask for with its timers and holds.
/// - [feastCollateTurn]: the collation's first user turn.
/// - [feastFingerprint]: a hash of everything the plan depends on, so a
///   plan made from other inputs reads as out of date.
/// - [FeastRunInputs]: the rest of what a run on the server is planned from,
///   beside its dishes' payloads; [feastBegin] turns them, with the
///   breakdowns, into the setup and the first turn, on the phone's Dart or
///   the server's copy of it.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../../recipes/domain/line_override.dart';
import '../../recipes/domain/recipe.dart';
import 'feast.dart';
import 'feast_breakdown.dart';
import 'feast_breakdown_key.dart';
import 'feast_clock.dart';
import 'feast_json.dart';
import 'feast_plan_draft.dart';
import 'feast_recipe_payload.dart';
import 'feast_setup.dart';
import 'home_kitchen.dart';

/// [recipe] as the week cooks it: a line the week leaves out is gone, a
/// changed line has the week's values, an optional line the week asked for
/// is no longer optional, and an added line comes last. Every other line,
/// optional ones included, is as the recipe has it: the breakdown cannot
/// know which optional lines a cook will skip.
Recipe feastRecipeAsThisWeek(Recipe recipe, List<LineOverride> overrides) {
  if (overrides.isEmpty) return recipe;
  final byLine = <String, LineOverride>{
    for (final o in overrides)
      if (o.recipeLineItemId != null) o.recipeLineItemId!: o,
  };
  final groups = [
    for (final group in recipe.groups)
      group.copyWith(
        items: [
          for (final line in group.items)
            ?switch (byLine[line.id]?.action) {
              LineOverrideAction.exclude => null,
              LineOverrideAction.replace => applyOverride(
                line,
                byLine[line.id]!,
              ),
              LineOverrideAction.include => line.copyWith(optional: false),
              LineOverrideAction.add || null => line,
            },
        ],
      ),
  ];
  final added = [
    for (final o in overrides)
      if (o.action == LineOverrideAction.add) addedLine(o),
  ];
  if (added.isNotEmpty) {
    if (groups.isEmpty) {
      groups.add(IngredientGroup(id: '${recipe.id}-week', items: added));
    } else {
      groups[groups.length - 1] = groups.last.copyWith(
        items: [...groups.last.items, ...added],
      );
    }
  }
  return recipe.copyWith(groups: groups);
}

/// The whole setup a plan is made and checked against.
///
/// [recipes] are the payloads the breakdowns were read from and
/// [breakdowns] each one's tasks as the model wrote them, in the same order.
/// The holds and prep marks come from the breakdowns, never the plan.
FeastSetup feastSetupFor({
  required int eatAt,
  required HomeKitchen kitchen,
  required int cooks,
  required List<FeastRecipePayload> recipes,
  required List<Map<String, Object?>> breakdowns,
}) {
  final dishes = <FeastDish>[];
  final seen = <String>{};
  final required = <String>{};
  final timers = <String, FeastTimer>{};
  for (final r in recipes) {
    if (seen.add(r.dish)) {
      dishes.add(FeastDish(id: r.dish, title: r.json['title']! as String));
    }
    required.addAll(r.requiredSources);
    for (final MapEntry(:key, :value) in r.timers.entries) {
      timers[key] = value;
    }
  }
  final holds = <String, FeastHold>{};
  for (final b in breakdowns) {
    final tasks = b['tasks'];
    if (tasks is! List) continue;
    for (final t in tasks) {
      if (t is! Map) continue;
      final id = t['id'];
      if (id is! String) continue;
      final minutes = t['holds_minutes'];
      final sources = t['sources'];
      final temp = t['temp_c'];
      holds[id] = FeastHold(
        minutes: minutes is num ? minutes.toInt() : null,
        sources: sources is List ? {for (final s in sources) '$s'} : const {},
        prep: t['prep'] == true,
        tempC: t['place'] == 'oven' && temp is num ? temp.toInt() : null,
      );
    }
  }
  return FeastSetup(
    serveAt: eatAt,
    kitchen: kitchen.toSetup(),
    cooks: cooks,
    dishes: dishes,
    requiredSources: required,
    timers: timers,
    holds: holds,
  );
}

/// The collation's first user turn, keys in the function's order: `{title,
/// day, servings, setup, breakdowns, draft}`. The setup is whole and none of
/// it is null: `serve_at`, the `kitchen` (ring sizes summed into
/// `hob_rings`), the `cooks` as a count, the `dishes` and the
/// `required_sources`. The timers and holds stay out: they are the
/// checker's, not the agent's. The draft is code's first plan, check `c1`,
/// with what the checker says of it ([feastPlanDraftCheck]); a breakdown that
/// cannot be read throws a [FormatException].
String feastCollateTurn({
  required String title,
  required DateTime day,
  required int servings,
  required FeastSetup setup,
  required List<Map<String, Object?>> breakdowns,
}) => jsonEncode({
  'title': title,
  'day': _isoDate(day),
  'servings': servings,
  'setup': {
    'serve_at': formatClock(setup.serveAt),
    'kitchen': setup.kitchen.toJson(),
    'cooks': setup.cooks,
    'dishes': [for (final d in setup.dishes) d.toJson()],
    'required_sources': setup.requiredSources.toList(),
  },
  'breakdowns': breakdowns,
  'draft': feastPlanDraftCheck(setup, [
    for (final (i, b) in breakdowns.indexed)
      FeastBreakdown.fromJson(b, 'breakdowns[$i]'),
  ]),
});

/// What a plan depends on, as a lower-case hex sha-256: each dish's
/// breakdown key (the recipe as the week cooks it, at its servings, so a
/// recipe edit, a week line edit, the servings and Scale to all move it),
/// the time to eat, how many cook and the kitchen. The feast's name and
/// slot are not in it.
String feastFingerprint({
  required List<String> breakdownKeys,
  required int eatAt,
  required int cooks,
  required HomeKitchen kitchen,
}) => sha256
    .convert(
      utf8.encode(
        feastCanonicalJson({
          'breakdowns': breakdownKeys,
          'serve_at': formatClock(eatAt),
          'cooks': cooks,
          'kitchen': kitchen.toJson(),
        }),
      ),
    )
    .toString();

/// Each dish of a feast as the breakdown reads it: [recipes] by id, with the
/// week's [overrides] by recipe id, at the feast's servings. A dish whose
/// recipe is missing is left out; the caller says so.
List<FeastRecipePayload> feastPayloadsFor({
  required int servings,
  required List<String> recipeIds,
  required Map<String, Recipe> recipes,
  required Map<String, List<LineOverride>> overrides,
}) => [
  for (final id in recipeIds)
    if (recipes[id] case final recipe?)
      feastRecipePayload(
        feastRecipeAsThisWeek(recipe, overrides[id] ?? const []),
        servings: servings.toDouble(),
      ),
];

/// [feastFingerprint] straight from the feast's inputs.
String feastFingerprintFor({
  required Feast feast,
  required HomeKitchen kitchen,
  required Map<String, Recipe> recipes,
  required Map<String, List<LineOverride>> overrides,
}) {
  final draft = feast.toDraft();
  final payloads = feastPayloadsFor(
    servings: draft.servings,
    recipeIds: [for (final d in feast.dishes) d.recipeId],
    recipes: recipes,
    overrides: overrides,
  );
  return feastFingerprint(
    breakdownKeys: [for (final p in payloads) feastBreakdownKey(p)],
    eatAt: feast.eatAt,
    cooks: feast.cooks,
    kitchen: kitchen,
  );
}

/// What a run on the server is planned from besides its dishes: the feast's
/// title and day, the servings every dish is made for, the time to eat, how
/// many cook, the home's kitchen, and how many dishes the run has (the server
/// starts once that many have arrived).
@immutable
class FeastRunInputs {
  const FeastRunInputs({
    required this.title,
    required this.day,
    required this.servings,
    required this.eatAt,
    required this.cooks,
    required this.kitchen,
    required this.dishes,
  });

  /// [toJson] read back; throws a [FormatException] naming what it could not
  /// read.
  factory FeastRunInputs.fromJson(Object? json) {
    final map = readMap(json, 'inputs');
    final kitchen = HomeKitchen.tryParse(map['kitchen']);
    if (kitchen == null) {
      throw const FormatException('inputs.kitchen: unreadable');
    }
    final day = DateTime.tryParse(readString(map, 'day', 'inputs'));
    if (day == null) throw const FormatException('inputs.day: a date');
    return FeastRunInputs(
      title: readString(map, 'title', 'inputs'),
      day: DateTime(day.year, day.month, day.day),
      servings: readPositiveInt(map, 'servings', 'inputs'),
      eatAt: readClock(map, 'eat_at', 'inputs'),
      cooks: readPositiveInt(map, 'cooks', 'inputs'),
      kitchen: kitchen,
      dishes: readPositiveInt(map, 'dishes', 'inputs'),
    );
  }

  final String title;
  final DateTime day;
  final int servings;
  final int eatAt;
  final int cooks;
  final HomeKitchen kitchen;
  final int dishes;

  Map<String, Object?> toJson() => {
    'title': title,
    'day': _isoDate(day),
    'servings': servings,
    'eat_at': formatClock(eatAt),
    'cooks': cooks,
    'kitchen': kitchen.toJson(),
    'dishes': dishes,
  };
}

/// The setup a run's plan is checked against and its first turn, from its
/// [inputs], its dishes' [payloads] and each one's breakdown as the model
/// wrote it, in the same order.
({FeastSetup setup, String firstTurn}) feastBegin(
  FeastRunInputs inputs,
  List<FeastRecipePayload> payloads,
  List<Map<String, Object?>> breakdowns,
) {
  final setup = feastSetupFor(
    eatAt: inputs.eatAt,
    kitchen: inputs.kitchen,
    cooks: inputs.cooks,
    recipes: payloads,
    breakdowns: breakdowns,
  );
  return (
    setup: setup,
    firstTurn: feastCollateTurn(
      title: inputs.title,
      day: inputs.day,
      servings: inputs.servings,
      setup: setup,
      breakdowns: breakdowns,
    ),
  );
}

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
