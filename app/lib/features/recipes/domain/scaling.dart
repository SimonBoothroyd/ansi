/// Recipe scaling. Pure Dart. Scaling never mutates the stored recipe: the UI
/// renders [scaleGroups]' result. Imprecise units ("a pinch") are left
/// untouched, as `core/units`' [scale] guarantees.
library;

import '../../../core/units/number_format.dart';
import '../../../core/units/unit_words.dart';
import '../../../core/units/units.dart';
import 'component_math.dart';
import 'recipe.dart';

/// The count [recipe]'s written quantities are for: its servings, or the one
/// batch they are when it does not say what it serves.
double writtenCountOf(Recipe recipe) => recipe.servingsBase ?? 1;

/// The multiplier that takes [recipe] from its base to [target]: servings, or
/// batches when it does not say what it serves.
double scaleFactorFor(Recipe recipe, double target) =>
    target / writtenCountOf(recipe);

/// [item] with its quantity multiplied by [factor]. A line with no number or an
/// imprecise unit is returned unchanged.
///
/// A component line said in its target's own word (`2 blob`) has no catalog
/// unit, so no [LineItem.asQuantity]; a word is a fixed amount (ADR-0018), so
/// its count scales linearly like any other.
LineItem scaleLineItem(LineItem item, double factor) {
  final q = item.asQuantity;
  if (q != null) return item.copyWith(quantity: scale(q, factor).amount);
  final count = item.quantity;
  if (count != null && item.isMeasuredComponent) {
    return item.copyWith(quantity: count * factor);
  }
  return item;
}

/// [recipe]'s groups with every line item scaled to [target], order preserved.
/// See [scaleFactorFor].
List<IngredientGroup> scaleGroups(Recipe recipe, double target) {
  final factor = scaleFactorFor(recipe, target);
  return [
    for (final group in recipe.groups)
      group.copyWith(
        items: [for (final item in group.items) scaleLineItem(item, factor)],
      ),
  ];
}

/// The servings a person typed into the scaler (`3`, `1 3/4`, `1¾`, `2.5`),
/// kept to quarters, or null when it is no servings at all: blank, words,
/// nothing or less than a quarter, or past a thousand.
double? servingsFromText(String text) {
  final n = parseAmount(text);
  if (n == null || !n.isFinite || n > 1000) return null;
  final quarters = (n * 4).roundToDouble() / 4;
  return quarters <= 0 ? null : quarters;
}

/// `1 serving`, `1¾ servings`: how the scaler says its number.
String servingsWord(double servings) =>
    '${formatAmount(servings)} ${servings == 1 ? 'serving' : 'servings'}';

/// `1 batch`, `2½ batches`: how it says one of a recipe with no servings.
String batchesWord(double batches) =>
    '${formatAmount(batches)} ${batches == 1 ? 'batch' : 'batches'}';

/// How the scaler of [recipe] says [count]: servings, or batches when the
/// recipe does not say what it serves.
String scaleWord(Recipe recipe, double count) =>
    recipe.servingsBase == null ? batchesWord(count) : servingsWord(count);

/// The batches an amount typed into the scaler asks for. A bare number is
/// batches; a number and a unit (`160 g`) is measured against what one batch
/// makes ([yields]). Null when it is no amount, or in a unit [yields] cannot
/// answer.
double? batchesFromText(String text, List<YieldDenomination> yields) {
  final said = RegExp(r'^(.*?)([a-zA-Z][a-zA-Z .]*)?$').firstMatch(text.trim());
  final n = parseAmount(said?.group(1) ?? '');
  if (n == null || !n.isFinite || n <= 0) return null;
  final word = said?.group(2)?.trim();
  if (word == null || word.isEmpty) return n > 1000 ? null : n;
  final unit = unitFromLabel(word) ?? unitFromWord(word);
  if (unit == null) return null;
  final amount = resolveComponentAmount(
    quantity: n,
    unit: unit,
    yields: yields,
  );
  return switch (amount) {
    ResolvedComponentAmount(:final batches) when batches <= 1000 => batches,
    _ => null,
  };
}
