/// What a feast is planned from, and the calls that start, read and answer
/// its planning on the server. Pure Dart; the screen's controller drives it,
/// and the server (`feast-plan`) does the planning.
///
/// The inputs are built from this device's own rows, so they are built only
/// on a *Plan* tap and only once this device has caught up with the server
/// (*Caught up*): a feast, kitchen or recipe missing here before then means
/// *not here yet*, never *gone*.
library;

import 'package:meta/meta.dart';

import '../../recipes/domain/line_override.dart';
import '../../recipes/domain/recipe.dart';
import 'feast.dart';
import 'feast_inputs.dart';
import 'feast_recipe_payload.dart';
import 'feast_repository.dart';
import 'feast_run.dart';
import 'home_kitchen.dart';

/// The most rounds a run may have: one, then one more for each *Keep
/// planning*. Mirrors `FEAST_PLAN_MAX_ROUNDS` in `feast-plan`, which puts by
/// a *Keep planning* past it.
const feastMaxRounds = 10;

/// What the planner reads besides the feast and the home: kept as functions
/// so the planner holds no database.
@immutable
class FeastPlannerSources {
  const FeastPlannerSources({
    required this.recipe,
    required this.overrides,
    required this.memberNames,
  });

  /// One recipe as stored, or null when it is gone.
  final Future<Recipe?> Function(String recipeId) recipe;

  /// The week's line changes, by recipe id.
  final Future<Map<String, List<LineOverride>>> Function(DateTime weekStart)
  overrides;

  /// The household's members' names, by member id.
  final Future<Map<String, String>> Function() memberNames;
}

/// Everything a feast is planned from, read once as planning opens.
@immutable
class FeastPlanInputs {
  const FeastPlanInputs({
    required this.feast,
    required this.kitchen,
    required this.payloads,
    required this.servings,
    required this.fingerprint,
    this.missing = const [],
    this.withoutServings = const [],
  });

  final Feast feast;
  final HomeKitchen kitchen;

  /// Each dish as the breakdown reads it, in the feast's order.
  final List<FeastRecipePayload> payloads;

  final int servings;
  final String fingerprint;

  /// Titles of dishes whose recipe is no longer in the Library.
  final List<String> missing;

  /// Titles of dishes whose recipe does not say what it serves, so nothing
  /// scales them.
  final List<String> withoutServings;

  /// The dish titles, in order.
  List<String> get titles => [for (final p in payloads) '${p.json['title']}'];

  /// The server's request: the feast's inputs and each dish's recipe.
  FeastRunRequest request() => FeastRunRequest(
    feastId: feast.id,
    fingerprint: fingerprint,
    inputs: FeastRunInputs(
      title: feast.name,
      day: feast.day,
      servings: servings,
      eatAt: feast.eatAt,
      cooks: feast.cooks,
      kitchen: kitchen,
      dishes: payloads.length,
    ).toJson(),
    dishes: [
      for (final p in payloads)
        (
          dish: p.dish,
          title: '${p.json['title']}',
          recipeId: p.recipeId,
          payload: p.toJson(),
        ),
    ],
  );
}

/// What this device can plan a feast from, once it has caught up.
@immutable
sealed class FeastOpening {
  const FeastOpening();
}

/// The feast is not on this device: not here yet, or gone, which only the
/// server's read may say.
final class FeastOpenNotHere extends FeastOpening {
  const FeastOpenNotHere();
}

/// The home's kitchen is not set: it is asked for before anything is paid.
final class FeastOpenKitchen extends FeastOpening {
  const FeastOpenKitchen(this.feast);

  final Feast feast;
}

/// What it is planned from, and its saved plan, if any.
final class FeastOpenInputs extends FeastOpening {
  const FeastOpenInputs(this.inputs, this.record);

  final FeastPlanInputs inputs;
  final FeastPlanRecord? record;
}

/// Planning, the steps the screen's controller takes.
class FeastPlanner {
  FeastPlanner({
    required FeastRepository feasts,
    required HomeKitchenRepository kitchens,
    required FeastRunRepository runs,
    required FeastPlannerSources sources,
    required this.device,
    required this.memberId,
  }) : _feasts = feasts,
       _kitchens = kitchens,
       _runs = runs,
       _sources = sources;

  final FeastRepository _feasts;
  final HomeKitchenRepository _kitchens;
  final FeastRunRepository _runs;
  final FeastPlannerSources _sources;

  /// This phone, as a run names where it was asked.
  final String device;

  /// Who is signed in here; null while that is not known.
  final String? memberId;

  /// What [feastId] is planned from on this device. Asked only on a *Plan*
  /// tap, once caught up.
  Future<FeastOpening> open(String feastId) async {
    final feast = await _feasts.loadFeast(feastId);
    if (feast == null) return const FeastOpenNotHere();
    final kitchen = await _kitchens.loadKitchen();
    if (kitchen == null) return FeastOpenKitchen(feast);
    return FeastOpenInputs(
      await _inputs(feast, kitchen),
      await _feasts.loadPlan(feastId),
    );
  }

  Future<FeastPlanInputs> _inputs(Feast feast, HomeKitchen kitchen) async {
    final recipes = <String, Recipe>{};
    final missing = <String>[];
    final withoutServings = <String>[];
    for (final dish in feast.dishes) {
      final recipe = await _sources.recipe(dish.recipeId);
      if (recipe == null) {
        missing.add(dish.title ?? 'A dish');
      } else {
        recipes[dish.recipeId] = recipe;
        if (recipe.servingsBase == null) withoutServings.add(recipe.title);
      }
    }
    final overrides = await _sources.overrides(feast.weekStart);
    final servings = feast.toDraft().servings;
    return FeastPlanInputs(
      feast: feast,
      kitchen: kitchen,
      payloads: feastPayloadsFor(
        servings: servings,
        recipeIds: [for (final d in feast.dishes) d.recipeId],
        recipes: recipes,
        overrides: overrides,
      ),
      servings: servings,
      fingerprint: feastFingerprintFor(
        feast: feast,
        kitchen: kitchen,
        recipes: recipes,
        overrides: overrides,
      ),
      missing: missing,
      withoutServings: withoutServings,
    );
  }

  /// The feast as it is on this device, for the screen's words; null when
  /// it is not here.
  Future<Feast?> local(String feastId) => _feasts.loadFeast(feastId);

  /// The home's kitchen on this device; null until it is set or here.
  Future<HomeKitchen?> localKitchen() => _kitchens.loadKitchen();

  /// The feast's planning as the server has it.
  Future<FeastPlanningRead> read(String feastId, {bool withPlan = false}) =>
      _runs.read(feastId, withPlan: withPlan);

  /// The doorbell for [feastId]'s runs.
  Stream<FeastBell> changes(String feastId) => _runs.changes(feastId);

  /// Asks the server to plan from [inputs], as [mode]; [runId] is made once
  /// per tap.
  Future<FeastStartOutcome> start(
    FeastPlanInputs inputs, {
    required String runId,
    required FeastStartMode mode,
    String? replace,
  }) =>
      _runs.start(inputs.request(), runId: runId, mode: mode, replace: replace);

  /// Says [kind] to [runId]; [replyId] is made once per tap.
  Future<FeastReplyOutcome> reply(
    String runId,
    FeastReplyKind kind, {
    required String replyId,
    String? toolUseId,
    String? answer,
    int? round,
  }) => _runs.reply(
    runId,
    kind,
    replyId: replyId,
    toolUseId: toolUseId,
    answer: answer,
    round: round,
  );

  /// The saved plan of [feastId].
  Future<FeastPlanRecord?> plan(String feastId) => _feasts.loadPlan(feastId);

  /// The household's members' names, by member id.
  Future<Map<String, String>> memberNames() => _sources.memberNames();

  /// Sets the home's kitchen, from the first-time sheet.
  Future<void> kitchen(HomeKitchen kitchen) => _kitchens.setKitchen(kitchen);
}
