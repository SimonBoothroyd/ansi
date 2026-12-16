/// Planning one feast, end to end: what it is planned from, where planning
/// stands when the screen opens, the recipes gone through, the conversation
/// begun and carried on, and the plan saved. Pure Dart; the screen's
/// controller drives it and shows where it is.
library;

import 'package:meta/meta.dart';

import '../../recipes/domain/line_override.dart';
import '../../recipes/domain/recipe.dart';
import 'feast.dart';
import 'feast_breakdowns.dart';
import 'feast_collation.dart';
import 'feast_inputs.dart';
import 'feast_recipe_payload.dart';
import 'feast_relay.dart';
import 'feast_repository.dart';
import 'feast_setup.dart';
import 'feast_spend.dart';
import 'home_kitchen.dart';

/// The most rounds a collation may run: one, then one more for each *Keep
/// planning*. Mirrors `FEAST_MAX_ROUNDS` in the `feast` function, which
/// refuses a round past it.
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
    required this.cooks,
    required this.servings,
    required this.fingerprint,
    this.missing = const [],
  });

  final Feast feast;
  final HomeKitchen kitchen;

  /// Each dish as the breakdown reads it, in the feast's order.
  final List<FeastRecipePayload> payloads;

  /// Every cook, named.
  final List<FeastCook> cooks;
  final int servings;
  final String fingerprint;

  /// Titles of dishes whose recipe is no longer in the Library.
  final List<String> missing;

  /// The dish titles, in order, for the list of recipes gone through.
  List<String> get titles => [for (final p in payloads) '${p.json['title']}'];
}

/// Where planning stands as the screen opens.
@immutable
sealed class FeastOpening {
  const FeastOpening();
}

/// The feast is gone.
final class FeastOpenGone extends FeastOpening {
  const FeastOpenGone();
}

/// The home's kitchen is not set: it is asked for before anything is paid.
final class FeastOpenKitchen extends FeastOpening {
  const FeastOpenKitchen(this.feast);

  final Feast feast;
}

/// Planning is under way on another phone.
final class FeastOpenElsewhere extends FeastOpening {
  const FeastOpenElsewhere(this.feast, this.underWay, this.memberName);

  final Feast feast;
  final FeastUnderWay underWay;

  /// Whose phone, by name; null when the member is not known here.
  final String? memberName;
}

/// The saved plan is current and nothing is under way here.
final class FeastOpenPlanned extends FeastOpening {
  const FeastOpenPlanned(this.inputs, this.record);

  final FeastPlanInputs inputs;
  final FeastPlanRecord record;
}

/// Carry on the conversation kept on this phone.
final class FeastOpenResume extends FeastOpening {
  const FeastOpenResume(this.inputs, this.conversation);

  final FeastPlanInputs inputs;
  final FeastConversation conversation;
}

/// Plan from the start: the recipes, then the timings.
final class FeastOpenFresh extends FeastOpening {
  const FeastOpenFresh(this.inputs);

  final FeastPlanInputs inputs;
}

/// Planning, the steps the screen's controller takes.
class FeastPlanner {
  FeastPlanner({
    required FeastRepository feasts,
    required HomeKitchenRepository kitchens,
    required FeastBreakdowns breakdowns,
    required FeastConversationStore store,
    required FeastRelay relay,
    required FeastPlannerSources sources,
    required this.device,
    required this.memberId,
  }) : _feasts = feasts,
       _kitchens = kitchens,
       _breakdowns = breakdowns,
       _store = store,
       _relay = relay,
       _sources = sources;

  final FeastRepository _feasts;
  final HomeKitchenRepository _kitchens;
  final FeastBreakdowns _breakdowns;
  final FeastConversationStore _store;
  final FeastRelay _relay;
  final FeastPlannerSources _sources;

  /// This phone, as the under-way marker names it.
  final String device;

  /// Who is signed in here; null while that is not known.
  final String? memberId;

  /// Where planning [feastId] stands. [here] skips the other phone's
  /// marker: *Start over here*.
  Future<FeastOpening> open(String feastId, {bool here = false}) async {
    final feast = await _feasts.loadFeast(feastId);
    if (feast == null) return const FeastOpenGone();
    final kitchen = await _kitchens.loadKitchen();
    if (kitchen == null) return FeastOpenKitchen(feast);
    final inputs = await _inputs(feast, kitchen);
    final record = await _feasts.loadPlan(feastId);
    final kept = await _store.load(feastId);
    final underWay = record?.underWay;
    if (!here &&
        kept == null &&
        underWay != null &&
        underWay.device != device) {
      final names = await _sources.memberNames();
      return FeastOpenElsewhere(feast, underWay, names[underWay.memberId]);
    }
    if (kept != null && kept.fingerprint == inputs.fingerprint) {
      return FeastOpenResume(inputs, kept);
    }
    if (kept != null) await _store.clear(feastId);
    if (record != null &&
        record.hasPlan &&
        record.fingerprint == inputs.fingerprint &&
        (underWay == null || underWay.device == device)) {
      return FeastOpenPlanned(inputs, record);
    }
    return FeastOpenFresh(inputs);
  }

  Future<FeastPlanInputs> _inputs(Feast feast, HomeKitchen kitchen) async {
    final recipes = <String, Recipe>{};
    final missing = <String>[];
    for (final dish in feast.dishes) {
      final recipe = await _sources.recipe(dish.recipeId);
      if (recipe == null) {
        missing.add(dish.title ?? 'A dish');
      } else {
        recipes[dish.recipeId] = recipe;
      }
    }
    final overrides = await _sources.overrides(feast.weekStart);
    final names = await _sources.memberNames();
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
      cooks: feastCooksFor(feast.cooks, names),
      servings: servings,
      fingerprint: feastFingerprintFor(
        feast: feast,
        kitchen: kitchen,
        recipes: recipes,
        overrides: overrides,
      ),
      missing: missing,
    );
  }

  /// Says planning is under way here.
  Future<void> claim(String feastId) async {
    final who = memberId;
    if (who == null) return;
    await _feasts.markUnderWay(feastId, memberId: who, device: device);
  }

  /// Each recipe gone through, from the household's cache where it can be.
  Future<List<FeastBreakdownResult>> goThrough(
    FeastPlanInputs inputs, {
    void Function(int index, FeastBreakdownResult result)? onResult,
  }) => _breakdowns.forPayloads(inputs.payloads, onResult: onResult);

  /// The conversation's start, from recipes all gone through: the setup, the
  /// first turn, and what going through them cost.
  Future<FeastConversation> begin(
    FeastPlanInputs inputs,
    List<FeastBreakdownReady> ready, {
    double spentUsd = 0,
  }) async {
    final json = [for (final r in ready) r.json];
    final setup = feastSetupFor(
      eatAt: inputs.feast.eatAt,
      kitchen: inputs.kitchen,
      cooks: inputs.cooks,
      recipes: inputs.payloads,
      breakdowns: json,
    );
    final c = FeastConversation.start(
      fingerprint: inputs.fingerprint,
      setup: setup.toJson(),
      firstTurn: feastCollateTurn(
        title: inputs.feast.name,
        day: inputs.feast.day,
        servings: inputs.servings,
        setup: setup,
        breakdowns: json,
      ),
      spentUsd:
          spentUsd + ready.fold(0.0, (sum, r) => sum + feastUsageUsd(r.usage)),
    );
    await _store.save(inputs.feast.id, c);
    return c;
  }

  FeastCollation _collation(String feastId) =>
      FeastCollation(relay: _relay, store: _store, feastId: feastId);

  /// Runs the conversation on until Claude asks, submits, stops or reaches
  /// the round's limit.
  Future<FeastStep> carryOn(String feastId, FeastConversation c) =>
      _collation(feastId).run(c);

  /// [c] with the cook's answer to the question waiting, kept on the phone.
  Future<FeastConversation> reply(
    String feastId,
    FeastConversation c,
    String answer,
  ) async {
    final next = _collation(feastId).answer(c, answer);
    await _store.save(feastId, next);
    return next;
  }

  /// Keeps [plan] as the feast's plan: on the feast, for every phone, and
  /// the conversation on this phone done with. [clashes] are what still
  /// clashes when the cook chose *Use it as it is*.
  Future<void> keep(
    String feastId,
    FeastConversation c,
    Map<String, Object?> plan, {
    List<Map<String, Object?>>? clashes,
  }) async {
    await _feasts.savePlan(
      feastId,
      plan: plan,
      setup: c.setup,
      fingerprint: c.fingerprint,
      spentUsd: c.spentUsd,
      clashes: clashes,
      plannedBy: memberId,
    );
    await _store.clear(feastId);
  }

  /// Sets the home's kitchen, from the first-time sheet.
  Future<void> kitchen(HomeKitchen kitchen) => _kitchens.setKitchen(kitchen);

  /// Nothing worth carrying on: the conversation kept here thrown away, and
  /// no phone said to be planning, so another may start.
  Future<void> forget(String feastId) async {
    await _store.clear(feastId);
    await _feasts.clearUnderWay(feastId);
  }
}
