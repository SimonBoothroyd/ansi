/// What the Week, the form and Account read of feasts and the home's
/// kitchen, live.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../planning/data/planning_providers.dart';
import '../../recipes/domain/line_override.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import '../data/feast_providers.dart';
import '../domain/feast.dart';
import '../domain/feast_ingredients.dart';
import '../domain/feast_inputs.dart';
import '../domain/feast_live.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_run.dart';
import '../domain/home_kitchen.dart';

part 'feast_view_models.g.dart';

/// The feasts of the week beginning [weekStart].
@riverpod
Stream<List<Feast>> weekFeasts(Ref ref, DateTime weekStart) =>
    ref.watch(feastRepositoryProvider).watchWeekFeasts(weekStart);

/// One feast; null once it is gone.
@riverpod
Stream<Feast?> feastById(Ref ref, String feastId) =>
    ref.watch(feastRepositoryProvider).watchFeast(feastId);

/// A feast's saved plan.
@riverpod
Stream<FeastPlanRecord?> feastPlanRecord(Ref ref, String feastId) =>
    ref.watch(feastRepositoryProvider).watchPlan(feastId);

/// The status of a feast's newest run as it has synced here: a hint for
/// the row's badge and the feast form's lock, never the truth (the planning
/// screen reads the server). Null for none.
@riverpod
Stream<FeastRunStatus?> feastRunBadge(Ref ref, String feastId) =>
    ref.watch(feastRunRepositoryProvider).watchBadge(feastId);

/// What the kitchen has done to a feast's current plan: its ticks and its
/// nudges.
@riverpod
Stream<FeastLive> feastLive(Ref ref, String feastId) =>
    ref.watch(feastRepositoryProvider).watchLive(feastId);

/// This home's kitchen; null until it is set.
@riverpod
Stream<HomeKitchen?> homeKitchen(Ref ref) =>
    ref.watch(homeKitchenRepositoryProvider).watchKitchen();

/// This home's name (`Oak Road`).
@riverpod
Stream<String?> homeName(Ref ref) =>
    ref.watch(homeKitchenRepositoryProvider).watchHomeName();

/// The line changes of the week beginning [weekStart], by recipe id.
@riverpod
Stream<Map<String, List<LineOverride>>> feastWeekOverrides(
  Ref ref,
  DateTime weekStart,
) => ref.watch(weekVariantRepositoryProvider).watchWeekOverrides(weekStart);

/// Where a feast's row stands.
enum FeastStanding {
  /// Nothing saved yet.
  unplanned,

  /// A saved plan made from what the feast is now.
  planned,

  /// A saved plan, made before something changed outside the form: a dish
  /// changed for this week, a recipe edited, or the kitchen. The row says
  /// *plan again*.
  changedElsewhere,

  /// Being planned on the server. The row says *planning*, in grey.
  planning,

  /// Claude waits on a cook's answer. The row says *a question*, in amber.
  asking,
}

/// A feast's standing from its newest run, its plan record and what it is
/// planned from now; null while any of those is still loading.
@riverpod
FeastStanding? feastStanding(Ref ref, String feastId) {
  final feast = ref.watch(feastByIdProvider(feastId)).asData?.value;
  final record = ref.watch(feastPlanRecordProvider(feastId));
  final run = ref.watch(feastRunBadgeProvider(feastId));
  if (feast == null || !record.hasValue || !run.hasValue) return null;
  final status = run.value;
  if (status == FeastRunStatus.asking) return FeastStanding.asking;
  if (status != null && status.going) return FeastStanding.planning;
  final saved = record.value;
  if (saved == null || !saved.hasPlan) return FeastStanding.unplanned;
  final kitchen = ref.watch(homeKitchenProvider).asData?.value;
  final overrides = ref
      .watch(feastWeekOverridesProvider(feast.weekStart))
      .asData
      ?.value;
  if (kitchen == null || overrides == null) return null;
  final recipes = <String, Recipe>{};
  for (final dish in feast.dishes) {
    final recipe = ref.watch(recipeByIdProvider(dish.recipeId));
    if (!recipe.hasValue) return null;
    if (recipe.value case final r?) recipes[dish.recipeId] = r;
  }
  final now = feastFingerprintFor(
    feast: feast,
    kitchen: kitchen,
    recipes: recipes,
    overrides: overrides,
  );
  return now == saved.fingerprint
      ? FeastStanding.planned
      : FeastStanding.changedElsewhere;
}

/// A feast's recipes as this week cooks them, in the feast's order, and the
/// servings each is made for: what its plan's amounts are read from. Null
/// while any is still loading; a dish whose recipe is gone, or no longer says
/// what it serves, is left out.
@riverpod
FeastCooked? feastCooked(Ref ref, String feastId) {
  final feast = ref.watch(feastByIdProvider(feastId)).asData?.value;
  if (feast == null) return null;
  final overrides = ref
      .watch(feastWeekOverridesProvider(feast.weekStart))
      .asData
      ?.value;
  if (overrides == null) return null;
  final recipes = <Recipe>[];
  for (final dish in feast.dishes) {
    final recipe = ref.watch(recipeByIdProvider(dish.recipeId));
    if (!recipe.hasValue) return null;
    if (recipe.value case final r? when r.servingsBase != null) {
      recipes.add(
        feastRecipeAsThisWeek(r, overrides[dish.recipeId] ?? const []),
      );
    }
  }
  return (recipes: recipes, servings: feast.toDraft().servings.toDouble());
}
