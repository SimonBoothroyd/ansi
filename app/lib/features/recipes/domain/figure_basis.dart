/// What a recipe's macros and cost are stated for. Pure Dart.
///
/// A recipe that serves four is read per serving. One that says no servings is
/// read per 100 g when it states a weight, else per one of the unit it does
/// state, else for the whole batch: an amount the recipe gives, never a
/// serving made up for it.
library;

import 'package:meta/meta.dart';

import '../../../core/units/macros.dart';
import '../../../core/units/units.dart';
import 'component_math.dart';
import 'recipe.dart';
import 'recipe_cost.dart';
import 'recipe_macros.dart';

/// One stated amount of a recipe, as the [share] of a batch it is.
@immutable
class FigureBasis {
  const FigureBasis._({required this.share, required this.per});

  FigureBasis._amount(double amount, Unit unit, {required double of})
    : share = amount / of,
      per = 'per ${amount == 1 ? '' : '${amount.toInt()} '}${unit.label}';

  /// Every recipe that says what it serves.
  static const FigureBasis serving = FigureBasis._(
    share: null,
    per: 'per serving',
  );

  /// A recipe that says neither what it serves nor what it makes.
  static const FigureBasis batch = FigureBasis._(share: 1, per: 'whole batch');

  /// The share of one batch the figures are for. Null for a serving, whose
  /// figures the summaries carry themselves.
  final double? share;

  /// `per serving`, `per 100 g`, `per tbsp`, `whole batch`.
  final String per;

  /// The macros of one of these, or null when [summary] is incomplete.
  Macros? macrosOf(RecipeMacroSummary summary) => switch (share) {
    null => summary.perServing,
    final share => summary.perBatch?.scaledBy(share),
  };

  /// The cost of one of these, or null when [summary] is incomplete.
  double? centsOf(RecipeCostSummary summary) {
    final share = this.share;
    if (share == null) return summary.perServingCents;
    final total = summary.totalCents;
    return total == null ? null : total * share;
  }

  @override
  bool operator ==(Object other) =>
      other is FigureBasis && other.share == share && other.per == per;

  @override
  int get hashCode => Object.hash(share, per);

  @override
  String toString() => 'FigureBasis($per)';
}

/// The basis of a recipe serving [servingsBase] whose batch makes [yields].
///
/// A gram or a millilitre of anything rounds to nothing, so a metric amount is
/// read per 100, as a label is. Any stated weight is read in grams; a volume
/// said in spoons or cups keeps its own unit.
FigureBasis figureBasisOf({
  required double? servingsBase,
  required List<YieldDenomination> yields,
}) {
  if (servingsBase != null) return FigureBasis.serving;
  for (final y in yields) {
    if (y.unit.family == UnitFamily.mass) {
      return FigureBasis._amount(100, g, of: y.qty * y.unit.ratioToBase!);
    }
  }
  final stated = yields.firstOrNull;
  if (stated == null) return FigureBasis.batch;
  if (stated.unit == ml || stated.unit == l) {
    return FigureBasis._amount(
      100,
      ml,
      of: stated.qty * stated.unit.ratioToBase!,
    );
  }
  return FigureBasis._amount(1, stated.unit, of: stated.qty);
}

extension RecipeFigureBasis on Recipe {
  FigureBasis get figureBasis =>
      figureBasisOf(servingsBase: servingsBase, yields: yields);
}

extension RecipeSummaryFigureBasis on RecipeSummary {
  FigureBasis get figureBasis =>
      figureBasisOf(servingsBase: servingsBase, yields: yields);
}
