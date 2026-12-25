/// A feast as the Week holds it: a name, a day and slot, when to eat, who's
/// eating, how many are cooking, and the dishes. Pure Dart.
///
/// Each dish is an ordinary meal pointing at the feast, so shopping and Cook
/// read it as any meal. Every dish is made for the same number
/// ([FeastDraft.servings]): everyone eating, or one dish's own recipe
/// servings, so the leftovers come in whole portions.
library;

import 'dart:convert';

import 'package:meta/meta.dart';

import 'feast_clock.dart';
import 'feast_setup.dart'
    show feastCooksClamped, kFeastFewestCooks, kFeastMostCooks;

export 'feast_setup.dart'
    show feastCooksClamped, kFeastFewestCooks, kFeastMostCooks;

/// `feast.cooks` as stored, read as a count held to
/// [kFeastFewestCooks]..[kFeastMostCooks]. A row that still holds a list of
/// cooks (`[{"member_id": …}]`, as JSON text) reads as that many; anything
/// else unreadable reads as one.
int feastCooksFromRow(Object? stored) {
  if (stored is num) return feastCooksClamped(stored.toInt());
  if (stored is String) {
    final n = int.tryParse(stored.trim());
    if (n != null) return feastCooksClamped(n);
    try {
      final list = jsonDecode(stored);
      if (list is List) return feastCooksClamped(list.length);
    } on FormatException {
      return kFeastFewestCooks;
    }
  }
  return kFeastFewestCooks;
}

/// One dish of a feast: the meal it is on the Week, and its recipe.
@immutable
class FeastMeal {
  const FeastMeal({
    required this.entryId,
    required this.recipeId,
    required this.title,
    required this.servingsBase,
  });

  /// The `plan_entry` row.
  final String entryId;
  final String recipeId;

  /// The recipe's title as stored, or null when the recipe is gone.
  final String? title;

  /// What the recipe serves as written; null when it does not say, or is gone.
  final double? servingsBase;
}

/// A feast, read back from the Week.
@immutable
class Feast {
  const Feast({
    required this.id,
    required this.weekStart,
    required this.dayOfWeek,
    required this.mealSlot,
    required this.name,
    required this.eatAt,
    required this.eaterIds,
    required this.guests,
    required this.cooks,
    required this.dishes,
    this.scaleToRecipeId,
  });

  final String id;

  /// The first day of the feast's week, date-only.
  final DateTime weekStart;
  final int dayOfWeek;
  final String mealSlot;
  final String name;

  /// When everything is on the table, in minutes since the day's midnight.
  final int eatAt;
  final List<String> eaterIds;
  final int guests;

  /// How many are cooking: a count, nobody named.
  final int cooks;

  /// In the order they were added.
  final List<FeastMeal> dishes;

  /// Null: every dish is made for everyone eating.
  final String? scaleToRecipeId;

  /// The local calendar day of the feast.
  DateTime get day =>
      DateTime(weekStart.year, weekStart.month, weekStart.day + dayOfWeek);

  /// The feast as its form opens it.
  FeastDraft toDraft() => FeastDraft(
    name: name,
    mealSlot: mealSlot,
    eatAt: eatAt,
    eaterIds: eaterIds,
    guests: guests,
    cooks: cooks,
    dishes: [
      for (final d in dishes)
        FeastDishPick(
          recipeId: d.recipeId,
          title: d.title ?? '(deleted recipe)',
          servingsBase: d.servingsBase,
        ),
    ],
    scaleToRecipeId: scaleToRecipeId,
  );
}

/// A dish picked on the form, before it is a meal.
@immutable
class FeastDishPick {
  const FeastDishPick({
    required this.recipeId,
    required this.title,
    required this.servingsBase,
  });

  final String recipeId;
  final String title;

  /// Null when the recipe does not say: nothing can make it for a number of
  /// people until it does ([FeastDraft.withoutServings]).
  final double? servingsBase;

  @override
  bool operator ==(Object other) =>
      other is FeastDishPick &&
      other.recipeId == recipeId &&
      other.title == title &&
      other.servingsBase == servingsBase;

  @override
  int get hashCode => Object.hash(recipeId, title, servingsBase);
}

/// What the form holds: a feast to be, or a feast's values being edited.
@immutable
class FeastDraft {
  const FeastDraft({
    required this.name,
    required this.mealSlot,
    required this.eatAt,
    required this.eaterIds,
    required this.guests,
    required this.cooks,
    required this.dishes,
    this.scaleToRecipeId,
  });

  final String name;
  final String mealSlot;
  final int eatAt;
  final List<String> eaterIds;
  final int guests;

  /// How many are cooking, from [kFeastFewestCooks] to [kFeastMostCooks].
  final int cooks;
  final List<FeastDishPick> dishes;
  final String? scaleToRecipeId;

  /// How many are eating: the members ticked and the guests.
  int get eating => eaterIds.length + guests;

  /// The dishes whose recipe does not say what it serves. A feast is not
  /// planned while it has one: every dish is made for a number of people.
  List<FeastDishPick> get withoutServings => [
    for (final d in dishes)
      if (d.servingsBase == null) d,
  ];

  /// The dish [scaleToRecipeId] names, while it is still on the feast and says
  /// what it serves.
  FeastDishPick? get scaleToDish {
    for (final d in dishes) {
      if (d.recipeId == scaleToRecipeId && d.servingsBase != null) return d;
    }
    return null;
  }

  /// Every dish is made for this many: everyone eating, or the Scale to
  /// dish's own servings, rounded up to a whole portion.
  int get servings => scaleToDish?.servingsBase?.ceil() ?? eating;

  /// The form's button wakes once there's a name, two dishes that say what
  /// they serve and someone to eat. There is always someone to cook: the count
  /// starts at one.
  bool get canPlan =>
      name.trim().isNotEmpty &&
      dishes.length >= 2 &&
      withoutServings.isEmpty &&
      eating > 0;

  /// [name] trimmed, and the rest as is.
  FeastDraft copyWith({
    String? name,
    String? mealSlot,
    int? eatAt,
    List<String>? eaterIds,
    int? guests,
    int? cooks,
    List<FeastDishPick>? dishes,
    String? Function()? scaleToRecipeId,
  }) => FeastDraft(
    name: name ?? this.name,
    mealSlot: mealSlot ?? this.mealSlot,
    eatAt: eatAt ?? this.eatAt,
    eaterIds: eaterIds ?? this.eaterIds,
    guests: guests ?? this.guests,
    cooks: cooks ?? this.cooks,
    dishes: dishes ?? this.dishes,
    scaleToRecipeId: scaleToRecipeId == null
        ? this.scaleToRecipeId
        : scaleToRecipeId(),
  );
}

/// Whether [after] changes anything the plan depends on, against [before]:
/// the dishes, who's eating, the guests, Scale to, the time or how many
/// cook.
/// The name and the slot do not.
bool feastPlanAffected(FeastDraft before, FeastDraft after) =>
    !_sameList(before.dishes.map((d) => d.recipeId).toList(), [
      for (final d in after.dishes) d.recipeId,
    ]) ||
    !_sameSet(before.eaterIds, after.eaterIds) ||
    before.guests != after.guests ||
    before.scaleToDish?.recipeId != after.scaleToDish?.recipeId ||
    before.servings != after.servings ||
    before.eatAt != after.eatAt ||
    before.cooks != after.cooks;

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameSet(List<String> a, List<String> b) =>
    a.toSet().length == b.toSet().length && a.toSet().containsAll(b);

/// The Scale to control's label for a dish: `Nut Roast (serves 6)`.
String feastScaleDishLabel(FeastDishPick dish) => switch (dish.servingsBase) {
  final serves? => '${dish.title} (serves ${_whole(serves)})',
  null => dish.title,
};

/// Why a feast with [dish] on it is not planned, and what to do about it.
String feastNeedsServings(String dish) =>
    '$dish doesn’t say how many it serves. Set its servings on its recipe, '
    'or take it off the feast.';

/// The Scale to control's label for everyone: `Everyone eating (4)`.
String feastScaleEveryoneLabel(int eating) => 'Everyone eating ($eating)';

/// The line under Scale to: what every dish is made for, and what that
/// leaves over or short.
String feastScaleResult(FeastDraft draft) {
  final made = draft.servings;
  final over = made - draft.eating;
  if (draft.scaleToDish == null || over == 0) {
    return 'Every dish is made for $made.';
  }
  if (over > 0) {
    return 'Every dish is made for $made, so $over '
        '${over == 1 ? 'portion is' : 'portions are'} left over.';
  }
  return 'Every dish is made for $made, so ${-over} of you '
      '${-over == 1 ? 'goes' : 'go'} without.';
}

String _whole(double n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toString();

/// The times the form offers before `…`.
const kFeastEatAtPicks = [13 * 60, 14 * 60, 18 * 60, 19 * 60];

/// A new feast's time to eat.
const kFeastDefaultEatAt = 14 * 60;

/// `14:00`, as the form and the plan print a time.
String feastTimeLabel(int minutes) => formatClock(minutes);
