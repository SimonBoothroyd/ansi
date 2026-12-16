/// Planning domain entities: the [WeekPlan] the Week screen renders, its
/// [PlanEntry] meals and the household's [Member]s. Pure Dart.
///
/// Meal slots are free text; [kDefaultMealSlots] are the four the UI offers.
/// Which seven days a week is belongs to `core/week_shape.dart`.
library;

// Freezed needs each class's private `._` constructor before the factory (for
// the custom getters), which trips the unnamed-first sort lint.
// ignore_for_file: sort_unnamed_constructors_first
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/units/macros.dart';
import '../../../core/units/measure.dart';
import '../../../core/units/number_format.dart';
import '../../../core/units/units.dart';
import '../../recipes/domain/recipe_macros.dart' show IngredientNutrition;

part 'planning.freezed.dart';

/// A person in the household, referenced by id from [PlanEntry.eaterIds].
@freezed
abstract class Member with _$Member {
  const Member._();

  const factory Member({
    required String id,
    required String displayName,

    /// The person's usual portion as a multiple of one recipe serving, in
    /// quarter steps from 0.25 to 3. Read through [demandPortions].
    @Default(1.0) double portionFactor,

    /// Whether the person is in this household now: the household their
    /// phone was last moved to (0062). A new meal lists the people who are
    /// here, so someone away is left off until they visit. Any meal can still
    /// add them. Set by the server, never by hand.
    @Default(true) bool isHere,
  }) = _Member;

  /// The uppercase first letter of [displayName], or '?' when it is empty.
  String get initial =>
      displayName.trim().isEmpty ? '?' : displayName.trim()[0].toUpperCase();
}

/// Who a new meal lists before anyone picks: the members who are here
/// ([Member.isHere]), or everyone when nobody is, because a meal needs an
/// eater.
Set<String> defaultEaterIds(List<Member> members) {
  final usual = {
    for (final m in members)
      if (m.isHere) m.id,
  };
  return usual.isEmpty ? {for (final m in members) m.id} : usual;
}

/// The quick-pick portion factors. The `−`/`+` move in quarter steps between
/// [kPortionFactorMin] and [kPortionFactorMax]; a typed one can sit between
/// quarters.
const kPortionFactorPicks = [0.5, 0.75, 1.0, 1.25, 1.5];
const kPortionFactorMin = 0.25;
const kPortionFactorMax = 3.0;
const kPortionFactorStep = 0.25;

/// Whether [factor] is within [kPortionFactorMin]..[kPortionFactorMax] at
/// two decimals at most, mirroring the server's `numeric(4,2)` column and its
/// range check.
bool isValidPortionFactor(double factor) {
  if (factor < kPortionFactorMin - 1e-9 || factor > kPortionFactorMax + 1e-9) {
    return false;
  }
  final hundredths = factor * 100;
  return (hundredths - hundredths.roundToDouble()).abs() < 1e-6;
}

/// A typed usual portion (`3/4`, `¾`, `0.75`, `1 1/2`), kept as typed at the
/// server's two decimals (`2/3` is 0.67), or null when it is not an amount or
/// falls outside [kPortionFactorMin]..[kPortionFactorMax].
double? readPortionFactor(String text) {
  final value = parseAmount(text.replaceFirst(RegExp(r'^\s*[×x]\s*'), ''));
  if (value == null) return null;
  final kept = (value * 100).roundToDouble() / 100;
  return isValidPortionFactor(kept) ? kept : null;
}

/// The quarter above [factor]: a value between quarters rises to the next
/// one (`0.67` → `¾`). Null at [kPortionFactorMax].
double? portionStepUp(double factor) {
  const step = kPortionFactorStep;
  final next = ((factor + 1e-9) / step).floorToDouble() * step + step;
  return next <= kPortionFactorMax + 1e-9 ? next : null;
}

/// The quarter below [factor]: a value between quarters drops to the one
/// under it (`0.67` → `½`). Null at [kPortionFactorMin].
double? portionStepDown(double factor) {
  const step = kPortionFactorStep;
  final prev = ((factor - 1e-9) / step).ceilToDouble() * step - step;
  return prev >= kPortionFactorMin - 1e-9 ? prev : null;
}

/// Σ [Member.portionFactor] over [eaterIds]. An eater missing from the roster
/// counts as one portion.
double eatersDemand(
  Iterable<String> eaterIds,
  Map<String, Member> membersById,
) => eaterIds.fold(0, (sum, id) => sum + (membersById[id]?.portionFactor ?? 1));

/// An entry's demand in portions: the [PlanEntry.portions] override when set,
/// else [eatersDemand]. Fractional by design, and never rounded.
double demandPortions(PlanEntry entry, Map<String, Member> membersById) =>
    entry.portions?.toDouble() ?? eatersDemand(entry.eaterIds, membersById);

/// [memberId]'s share of [entry] in servings: their usual portion, or — under a
/// [PlanEntry.portions] override — the override shared out by the eaters'
/// factors. Zero when they are not eating it. The Week's lens, the eaten
/// figures and Health Connect all read a person's share through here.
double memberServings(
  PlanEntry entry,
  String memberId,
  Map<String, Member> membersById,
) {
  if (!entry.eaterIds.contains(memberId)) return 0;
  final factor = membersById[memberId]?.portionFactor ?? 1;
  final override = entry.portions;
  if (override == null) return factor;
  final factorsSum = eatersDemand(entry.eaterIds, membersById);
  return factorsSum <= 0 ? 0 : factor * override / factorsSum;
}

/// What a planned meal is. Derivations `switch` on it so the compiler checks
/// every kind is handled; a null `recipe_id` must never be read as "skip".
enum PlanEntryKind {
  /// A dish from the Library: cooked, bought, with macros from its own lines.
  recipe,

  /// A bare ingredient eaten as itself: bought, not cooked, weighed from its
  /// vocabulary row.
  ingredient,

  /// A meal eaten out: neither cooked nor bought, and counted only from stated
  /// macros.
  out,
}

/// One planned meal on [dayOfWeek] (0..6 from the week's first day) under a
/// free-text [mealSlot], eaten by [eaterIds].
///
/// Exactly one target is set (the server's `plan_entry_target_xor`): a recipe
/// ([recipeId]; its amount is its portions), an ingredient ([ingredientId],
/// with one portion's amount in [quantity] + [unit] or a named [measure]), or a
/// meal out ([label], optionally with stated per-portion [macros]). Branch on
/// [kind], never on a null [recipeId].
@freezed
abstract class PlanEntry with _$PlanEntry {
  const PlanEntry._();

  const factory PlanEntry({
    required String id,
    required int dayOfWeek,
    required String mealSlot,

    /// The dish, when this meal is a recipe.
    String? recipeId,
    String? recipeTitle,

    /// The vocabulary row, when this meal is a bare ingredient.
    String? ingredientId,
    String? ingredientName,

    /// The words of a meal eaten out, e.g. "Office lunch".
    String? label,

    /// One portion's stated macros for a meal eaten out. Null means not stated,
    /// never zero. Always null on the other two kinds.
    Macros? macros,

    /// The amount of one portion of an ingredient meal. Null (with [unit])
    /// states no amount and contributes nothing to a total. Always null on the
    /// other two kinds.
    double? quantity,
    Unit? unit,

    /// The persisted `measure_id`, kept even while [measure] is unresolved so a
    /// re-save never wipes the FK.
    String? measureId,

    /// The resolved named measure ("1 bar"); [unit] then holds the count
    /// fallback (`piece`).
    Measure? measure,

    /// The vocab row's macros, basis and density, denormalised so the week's
    /// macro sum needs no second watch. Null on a recipe meal and on an
    /// ingredient meal whose row has not synced.
    IngredientNutrition? nutrition,
    @Default(<String>[]) List<String> eaterIds,

    /// How many portions to cook for; null tracks the eater count.
    int? portions,

    /// Who said they ate this meal, and when: member id → the time they gave.
    /// Ticking never edits the plan, so [eaterIds] and [portions] stay what
    /// was cooked for. Only an eater's tick counts ([eatenBy]).
    @Default(<String, DateTime>{}) Map<String, DateTime> eatenAt,

    /// Set on a substitute: the planned meal this was eaten instead of. A
    /// substitute is never one of a week's planned meals; it hangs off the
    /// meal it replaced, in [had].
    String? insteadOf,

    /// What each member had instead of this meal: member id → the
    /// substitute. Never cooked, bought or costed; counted only in what that
    /// member ate.
    @Default(<String, PlanEntry>{}) Map<String, PlanEntry> had,

    /// The cooking (one pot) this recipe meal is cooked in or eaten from:
    /// set at its group's first tick, or when it is planned from a pot. Null
    /// before; such meals group by shelf life within their week. A cooking is
    /// bought and costed in the week of its earliest meal only.
    String? cooking,

    /// The first day (`YYYY-MM-DD`) of the week whose cooking this meal eats
    /// from, where that is another week than its own: that week's variant is
    /// what the pot holds. Derived on read, never stored.
    String? cookedInWeek,

    /// Whether this meal eats from food bought in no week (said by hand, or
    /// its cooking taken away): no week's variant is known, so the recipe
    /// stands as written. Derived on read, never stored.
    @Default(false) bool boughtNowhere,

    /// The feast this dish is one of. Week shows a feast's dishes as the
    /// feast's one row, never as meals of their own.
    String? feastId,

    /// When the row was written. A substitute without a time of its own in
    /// [eatenAt] was eaten when it was said ([hadAt]).
    DateTime? createdAt,
  }) = _PlanEntry;

  /// What this meal is, from whichever target column is set.
  PlanEntryKind get kind => label != null
      ? PlanEntryKind.out
      : ingredientId != null
      ? PlanEntryKind.ingredient
      : PlanEntryKind.recipe;

  /// The name this meal shows, or null when its recipe or vocab row is gone.
  String? get title => switch (kind) {
    PlanEntryKind.recipe => recipeTitle,
    PlanEntryKind.ingredient => ingredientName,
    PlanEntryKind.out => label,
  };

  /// Whether the variant of this meal's own week is what it is cooked by.
  /// False for a meal from another week's pot, which a change to this week's
  /// variant cannot reach.
  bool get cookedAsThisWeek => cookedInWeek == null && !boughtNowhere;

  /// The [portions] override, or the eater head-count — before portion factors.
  /// The demand a plan cooks for is [demandPortions].
  int get portionsOrDefault => portions ?? eaterIds.length;

  /// The eaters who said they ate it. A tick from someone no longer eating
  /// the meal is kept but not counted. A substitute is eaten by its eater by
  /// being there.
  Set<String> get eatenBy => insteadOf != null
      ? eaterIds.toSet()
      : {
          for (final id in eaterIds)
            if (eatenAt.containsKey(id)) id,
        };

  /// When [memberId] had what they had instead of this meal, which falls on
  /// [mealDay]: the time they gave, else when they said it, kept on the
  /// meal's day as a tick is. Null when they had nothing else.
  DateTime? hadAt(String memberId, {required DateTime mealDay}) {
    final instead = had[memberId];
    if (instead == null) return null;
    return instead.eatenAt[memberId] ??
        defaultEatenAt(mealDay: mealDay, now: instead.createdAt ?? mealDay);
  }

  /// The local calendar day this meal falls on in the week beginning
  /// [weekStart].
  DateTime dateIn(DateTime weekStart) =>
      DateTime(weekStart.year, weekStart.month, weekStart.day + dayOfWeek);
}

/// The days [entries] plan [recipeId] on, ascending and distinct.
List<int> cookedDaysOf(Iterable<PlanEntry> entries, String? recipeId) => <int>{
  for (final e in entries)
    if (e.recipeId == recipeId) e.dayOfWeek,
}.toList()..sort();

/// The days a change to this week's variant of [recipeId] covers:
/// [cookedDaysOf] less the meals of another week's pot.
List<int> variantDaysOf(Iterable<PlanEntry> entries, String? recipeId) =>
    cookedDaysOf(entries.where((e) => e.cookedAsThisWeek), recipeId);

/// When something said at [now] to be eaten, for a meal on [mealDay], was
/// eaten: now, on the meal's day; otherwise the meal's day at now's clock
/// time, so a late tick never lands on the wrong day.
DateTime defaultEatenAt({required DateTime mealDay, required DateTime now}) =>
    now.year == mealDay.year &&
        now.month == mealDay.month &&
        now.day == mealDay.day
    ? now
    : DateTime(mealDay.year, mealDay.month, mealDay.day, now.hour, now.minute);

/// What a member had instead of a planned meal: one of the three kinds a meal
/// can be, said for that member alone.
sealed class InsteadMeal {
  const InsteadMeal();
}

/// A recipe from the Library, at the member's usual portion.
final class InsteadRecipe extends InsteadMeal {
  const InsteadRecipe(this.recipeId);

  final String recipeId;
}

/// A bare ingredient, with one portion's amount as the quantity sheet said it.
final class InsteadIngredient extends InsteadMeal {
  const InsteadIngredient({
    required this.ingredientId,
    this.quantity,
    this.unit,
    this.measureId,
  });

  final String ingredientId;
  final double? quantity;
  final Unit? unit;
  final String? measureId;
}

/// A meal eaten out: its words, and its figures if they were stated.
final class InsteadOut extends InsteadMeal {
  const InsteadOut(this.label, {this.macros});

  final String label;
  final Macros? macros;
}

/// The words for a meal whose recipe or vocab row is gone, one sentence per
/// kind. A meal eaten out keeps its own label.
String deletedTargetLabel(PlanEntry entry) => switch (entry.kind) {
  PlanEntryKind.recipe => '(deleted recipe)',
  PlanEntryKind.ingredient => '(deleted food)',
  PlanEntryKind.out => '(that meal)',
};

/// One week, addressed by [weekStart] (the date of its first day, date-only),
/// holding every meal planned across it.
@freezed
abstract class WeekPlan with _$WeekPlan {
  const WeekPlan._();

  const factory WeekPlan({
    required String id,
    required DateTime weekStart,
    String? label,
    @Default(<PlanEntry>[]) List<PlanEntry> entries,
  }) = _WeekPlan;

  /// The entries on [dayOfWeek], ordered by meal slot then stored order.
  /// Decorates with the source index because [List.sort] is not stable.
  List<PlanEntry> entriesForDay(int dayOfWeek) {
    final day = entries.where((e) => e.dayOfWeek == dayOfWeek).toList();
    final indexed = [for (var i = 0; i < day.length; i++) (i, day[i])]
      ..sort((a, b) {
        final ra = mealSlotRank(a.$2.mealSlot);
        final rb = mealSlotRank(b.$2.mealSlot);
        return ra != rb ? ra.compareTo(rb) : a.$1.compareTo(b.$1);
      });
    return [for (final p in indexed) p.$2];
  }
}

/// The meal slots the UI offers, in day order. Users may type any other label.
const kDefaultMealSlots = ['Breakfast', 'Lunch', 'Dinner', 'Snack'];

/// The slot a new meal starts on: the first of [kDefaultMealSlots] that none of
/// [dayEntries] fills, or Dinner when all are. Case-insensitive; a custom slot
/// fills none of them.
String defaultMealSlot(Iterable<PlanEntry> dayEntries) {
  final taken = {for (final e in dayEntries) e.mealSlot.trim().toLowerCase()};
  return kDefaultMealSlots.firstWhere(
    (s) => !taken.contains(s.toLowerCase()),
    orElse: () => 'Dinner',
  );
}

/// Orders a meal slot within a day: known slots in meal order, then custom
/// slots. Case-insensitive.
int mealSlotRank(String slot) {
  final i = kDefaultMealSlots.indexWhere(
    (s) => s.toLowerCase() == slot.toLowerCase(),
  );
  return i < 0 ? kDefaultMealSlots.length : i;
}

/// One recipe whose this-week edits a copy did not carry, and how many. A copy
/// carries the optional ticks and never the edits (swaps, amounts, additions,
/// leave-outs), and names what it left.
typedef VariantLeftBehind = ({String recipeTitle, int changes});

/// What a copy of last week carried, and what it could not.
typedef CopyLastWeekResult = ({
  int meals,
  List<VariantLeftBehind> variantsLeftBehind,
});

/// How many meals [entries] make: each meal once, and a feast once however
/// many dishes it has, as the Week draws it.
int mealsIn(Iterable<PlanEntry> entries) {
  var meals = 0;
  final feasts = <String>{};
  for (final e in entries) {
    final feast = e.feastId;
    if (feast == null) {
      meals++;
    } else {
      feasts.add(feast);
    }
  }
  return meals + feasts.length;
}
