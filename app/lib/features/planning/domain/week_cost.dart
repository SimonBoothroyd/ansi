/// What a planned week costs to cook. Pure Dart. See ADR-0017.
///
/// Sums `per serving × portions` over the meals that resolved, as
/// `sumPlannedMacros` does, and names what kept the rest out. A recipe with an
/// unpriced line has no cost, so its meal is left out whole. A bare ingredient
/// meal is weighed like `ingredientPortionMacros` and priced at the price its
/// row's cost reads (`costPriceOf`), per basis unit.
library;

import '../../../core/result/result.dart';
import '../../../core/units/measure.dart';
import '../../../core/units/units.dart';
import '../../cook_plan/domain/cook_plan.dart' show AheadBatch, JarUse;
import '../../ingredients/domain/price.dart';
import '../../recipes/domain/line_basis.dart';
import '../../recipes/domain/recipe_cost.dart';
import 'planning.dart';

/// What a set of planned meals costs, and what it could not price.
typedef PlannedCost = ({
  /// The sum over the meals that resolved, in cents. Null when none did.
  double? cents,

  /// Meals that joined [cents].
  int counted,

  /// Meals in scope, after the lens — the denominator [counted] is out of.
  int considered,

  /// Each distinct thing that kept a meal out, in the order met: an unpriced
  /// recipe line, or an unpriced ingredient meal.
  List<String> unpriced,
});

/// What one portion of a bare ingredient meal costs, or why it cannot be said,
/// in [CostLineReason]'s terms. The caller multiplies by the entry's demand.
typedef PortionCost = ({double? cents, CostLineReason? reason});

PortionCost ingredientPortionCost(PlanEntry entry, UnitPrice? price) {
  final nutrition = entry.nutrition;
  final quantity = entry.quantity;
  final unit = entry.unit;
  // Only dimension facts are read here, nothing nutritional (ADR-0017).
  // The reasons `ingredientPortionMacros` gives the same meal.
  if (nutrition == null) {
    return (cents: null, reason: CostLineReason.unknownIngredient);
  }
  if (quantity == null || unit == null) {
    return (cents: null, reason: CostLineReason.noAmount);
  }
  final row = (
    basis: nutrition.basis,
    densityGPerMl: nutrition.densityGPerMl,
    pieceBasisAmount: nutrition.pieceBasisAmount,
  );

  final measure = entry.measure;
  final double? amount;
  if (measure != null) {
    amount = switch (convertMeasure(
      quantity,
      measure,
      to: row.basis.baseUnit,
      densityGPerMl: row.densityGPerMl,
    )) {
      Ok(:final value) => value.amount,
      Err() => null,
    };
  } else if (entry.measureId != null) {
    // An unsynced measure weighs nothing yet, and a count joins no mass or
    // volume.
    amount = null;
  } else {
    amount = quantityInBasis(quantity, unit, row);
  }
  if (amount == null) {
    return (
      cents: null,
      // A bare count is fixed on the ingredient; an unsynced measure is not.
      reason: unit.family == UnitFamily.count && entry.measureId == null
          ? CostLineReason.needsWeight
          : CostLineReason.needsDensity,
    );
  }
  if (price == null) return (cents: null, reason: CostLineReason.noPrice);
  if (price.basis != row.basis) {
    return (cents: null, reason: CostLineReason.priceOffBasis);
  }
  final per100 = price.per100;
  return switch (per100) {
    Ok(:final value) => (cents: value.cents * amount / 100, reason: null),
    // The price's own refusals (empty pack, nothing paid) pass through.
    Err() => (cents: null, reason: CostLineReason.noPrice),
  };
}

/// Sums `perServing × servings` over [entries]; see `sumPlannedMacros` for
/// `servings` under a lens.
///
/// [costFor] returns a recipe's cost summary; null (gone or not loaded)
/// excludes the meal by name. [priceFor] returns the price a vocabulary row's
/// cost reads, which ingredient meals are costed from.
///
/// A cooking is bought and costed in the week of its earliest meal, for what
/// it made: [cookings] are the ones bought in this week, each with the meals
/// of the week it covers. The household's figure costs each once at its
/// portions; under a lens its meals here are the member's shares, as any
/// meal. A meal in a cooking bought elsewhere (or food said by hand) was
/// bought there: like a meal out, neither a cost nor a gap here.
///
/// A batch made ahead ([madeAhead]) is costed whole in the week it is made,
/// in the household's figure only, as nobody eats it. A meal that takes a
/// line from a jar ([fromJars]) is costed without that line, whose jar was
/// paid for then: a sub-recipe nothing can price no longer keeps it out.
///
/// A feast is one meal however many dishes it has, as `sumPlannedMacros`
/// reads it: considered once, and counted only when every dish of it in
/// scope was priced. Every dish priced still adds to the cents.
PlannedCost sumPlannedCost(
  Iterable<PlanEntry> entries, {
  required RecipeCostSummary? Function(String recipeId) costFor,
  required UnitPrice? Function(String ingredientId) priceFor,
  String? lensMemberId,
  Map<String, Member> membersById = const {},
  Iterable<({String recipeId, double portions, Set<String> entryIds})>
      cookings =
      const [],
  Iterable<AheadBatch> madeAhead = const [],
  Map<String, ({double portions, List<JarUse> uses})> fromJars = const {},
}) {
  final boughtHere = {for (final c in cookings) ...c.entryIds};
  double? total;
  var counted = 0;
  var considered = 0;
  final unpriced = <String>[];
  // A feast's dishes in scope, and those of them not priced: the feast is
  // one meal, counted only when none is.
  final feasts = <String>{};
  final feastsShort = <String>{};

  void name(String what) {
    if (what.isNotEmpty && !unpriced.contains(what)) unpriced.add(what);
  }

  // Whether [summary] is short of a price only on lines a jar answers, and so
  // is priced without them.
  bool shortOnlyOf(List<JarUse> uses, RecipeCostSummary summary) {
    final lines = {
      for (final u in uses)
        if (u.via == null) u.lineId,
    };
    return summary.unpriced.isNotEmpty &&
        summary.unpriced.every((n) => lines.contains(n.lineId));
  }

  // [cents] less what [uses] paid for when their jars were made, shared over
  // [parts].
  double lessJars(double cents, List<JarUse> uses, double parts) {
    var paid = 0.0;
    for (final use in uses) {
      final batch = costFor(use.recipeId)?.totalCents;
      if (batch != null) paid += batch * (use.batches ?? 0);
    }
    final left = cents - paid / parts;
    return left < 0 ? 0 : left;
  }

  // What a serving of an entry's dish costs, less what came from a jar.
  double? servingCents(String entryId, RecipeCostSummary summary) {
    final jars = fromJars[entryId];
    if (jars == null || jars.portions <= 0) return summary.perServingCents;
    final cents =
        summary.perServingCents ??
        (shortOnlyOf(jars.uses, summary)
            ? summary.pricedPerServingCents
            : null);
    return cents == null ? null : lessJars(cents, jars.uses, jars.portions);
  }

  // The cost of a cooking's serving, by its first meal here.
  final cookingServing = <String, double?>{};

  for (final entry in entries) {
    final eaters = entry.eaterIds;
    if (lensMemberId != null &&
        eaters.isNotEmpty &&
        !eaters.contains(lensMemberId)) {
      continue;
    }
    // A substitute hangs off the meal it replaced and is never a feast's dish.
    final feast = entry.insteadOf == null ? entry.feastId : null;
    if (feast == null) considered++;

    final label = entry.title ?? deletedTargetLabel(entry);
    final factorsSum = eatersDemand(eaters, membersById);
    final demand = demandPortions(entry, membersById);
    if (demand <= 0 ||
        (lensMemberId != null && (eaters.isEmpty || factorsSum <= 0))) {
      // No eaters means no demand; not a pricing gap, so nothing is named.
      if (feast != null) {
        feasts.add(feast);
        feastsShort.add(feast);
      }
      continue;
    }

    // A meal in a cooking bought elsewhere was costed there.
    if (entry.cooking != null && !boughtHere.contains(entry.id)) {
      if (feast == null) considered--;
      continue;
    }

    // Every kind is handled explicitly. A meal eaten out is neither a cost nor
    // a gap: it is skipped unnamed and uncounted.
    if (feast != null) feasts.add(feast);
    final double? perServing;
    switch (entry.kind) {
      case PlanEntryKind.out:
        if (feast == null) considered--;
        continue;
      case PlanEntryKind.ingredient:
        // An ingredient meal always names a vocabulary row.
        final priced = ingredientPortionCost(
          entry,
          priceFor(entry.ingredientId!),
        );
        if (priced.cents == null) {
          name(label);
          if (feast != null) feastsShort.add(feast);
          continue;
        }
        perServing = priced.cents;
      case PlanEntryKind.recipe:
        final summary = entry.recipeTitle == null
            ? null
            : costFor(entry.recipeId!);
        if (summary == null) {
          name(label);
          if (feast != null) feastsShort.add(feast);
          continue;
        }
        final cents = servingCents(entry.id, summary);
        if (cents == null) {
          // The recipe's unpriced lines, passed through by name; with none,
          // it is the recipe that does not say what a portion is.
          if (summary.unpriced.isEmpty && !summary.incomplete) name(label);
          for (final note in summary.unpriced) {
            name(note.name);
          }
          if (feast != null) feastsShort.add(feast);
          continue;
        }
        perServing = cents;
        // The household's figure costs a cooking once, below.
        if (lensMemberId == null && boughtHere.contains(entry.id)) {
          cookingServing[entry.id] = cents;
          if (feast == null) counted++;
          continue;
        }
    }

    final servings = lensMemberId == null
        ? demand
        : (membersById[lensMemberId]?.portionFactor ?? 1) *
              (entry.portions == null ? 1 : demand / factorsSum);
    total = (total ?? 0) + perServing! * servings;
    if (feast == null) counted++;
  }

  // Each cooking bought this week, once, for what it made.
  if (lensMemberId == null) {
    for (final cooking in cookings) {
      final summary = costFor(cooking.recipeId);
      if (summary == null || cooking.portions <= 0) continue;
      final perServing =
          cooking.entryIds
              .map((id) => cookingServing[id])
              .nonNulls
              .firstOrNull ??
          summary.perServingCents;
      if (perServing == null) continue;
      total = (total ?? 0) + perServing * cooking.portions;
    }
    for (final batch in madeAhead) {
      final summary = costFor(batch.recipeId);
      final cents =
          summary?.totalCents ??
          (summary != null && shortOnlyOf(batch.uses, summary)
              ? summary.pricedCents
              : null);
      if (cents != null) {
        total = (total ?? 0) + lessJars(cents * batch.batches, batch.uses, 1);
        continue;
      }
      // Bought for, so what kept it out is named like a meal's.
      if (summary == null || summary.unpriced.isEmpty) {
        name(batch.title);
      } else {
        for (final note in summary.unpriced) {
          name(note.name);
        }
      }
    }
  }

  return (
    cents: total,
    counted: counted + feasts.difference(feastsShort).length,
    considered: considered + feasts.length,
    unpriced: List.unmodifiable(unpriced),
  );
}
