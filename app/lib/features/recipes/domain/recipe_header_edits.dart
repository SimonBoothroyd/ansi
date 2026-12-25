/// The rules behind every header edit, as pure transforms on a [Recipe]. Pure
/// Dart. Shared by the recipe editor's notifier and the import review's
/// controller, so neither can leave an invalid header behind.
library;

import '../../../core/units/recipe_measure.dart';
import 'component_math.dart';
import 'recipe.dart';
import 'recipe_measure_authoring.dart';

extension RecipeHeaderEdits on Recipe {
  /// How many it serves; null when it does not say. A non-positive count reads
  /// as one serving (the DB forbids zero).
  Recipe withServings(double? servings) =>
      copyWith(servingsBase: servings != null && servings <= 0 ? 1 : servings);

  /// Sets what one batch makes, in up to two denominations. Blank amounts and
  /// a second one in the first's family are left out, and what is left closes
  /// up: clearing the first makes the second the first, as the server's check
  /// requires.
  Recipe withYields(List<YieldDenomination> yields) {
    final kept = <YieldDenomination>[];
    for (final y in yields) {
      if (y.qty <= 0 || kept.length == 2) continue;
      if (kept.any((k) => k.unit.family == y.unit.family)) continue;
      kept.add(y);
    }
    final first = kept.firstOrNull;
    final second = kept.length > 1 ? kept[1] : null;
    return copyWith(
      yieldQty: first?.qty,
      yieldUnit: first?.unit,
      yieldQty2: second?.qty,
      yieldUnit2: second?.unit,
    );
  }

  /// The cook time in seconds; null or non-positive leaves it unset.
  /// Independent of the total time.
  Recipe withCookTime(int? seconds) =>
      copyWith(cookTimeSeconds: _positiveOrNull(seconds));

  /// The total time in seconds; null (or non-positive) leaves it unset.
  Recipe withTotalTime(int? seconds) =>
      copyWith(totalTimeSeconds: _positiveOrNull(seconds));

  /// The fridge shelf life in days; null or non-positive leaves it unset, and
  /// the cook plan then never splits this recipe.
  Recipe withKeepsForDays(int? days) =>
      copyWith(keepsForDays: _positiveOrNull(days));

  /// Whether the dish freezes. Clearing it also drops the freezer window.
  // ignore: avoid_positional_boolean_parameters
  Recipe withFreezable(bool freezable) => copyWith(
    freezable: freezable,
    freezerDays: freezable ? freezerDays : null,
  );

  /// The freezer shelf life in days; null or non-positive means no limit.
  Recipe withFreezerDays(int? days) =>
      copyWith(freezerDays: _positiveOrNull(days));

  /// Seats the recipe's measures as the editor left them (ADR-0018), stamping
  /// each with this recipe's id and its position as `sort_order`. Validity is
  /// [authorRecipeMeasure]'s job. A `makes` edit does not touch them (ADR-0018
  /// rule 5); an orphaned word is warned about, not dropped.
  Recipe withMeasures(List<RecipeMeasure> measures) => copyWith(
    measures: [
      for (final (index, m) in measures.indexed)
        m.copyWith(recipeId: id, sortOrder: index),
    ],
  );

  /// Files the recipe into [bookId], clearing the section.
  Recipe withBook(String bookId) => copyWith(bookId: bookId, sectionId: null);

  /// Sets (or clears, with null) the section within the current book.
  Recipe withSection(String? sectionId) => copyWith(sectionId: sectionId);
}

int? _positiveOrNull(int? value) =>
    (value == null || value <= 0) ? null : value;
