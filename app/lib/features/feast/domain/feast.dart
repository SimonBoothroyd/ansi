/// A feast as the Week holds it: a name, a day and slot, when to eat, who's
/// eating, who's cooking, and the dishes. Pure Dart.
///
/// Each dish is an ordinary meal pointing at the feast, so shopping and Cook
/// read it as any meal. Every dish is made for the same number
/// ([FeastDraft.servings]): everyone eating, or one dish's own recipe
/// servings, so the leftovers come in whole portions.
library;

import 'package:meta/meta.dart';

import 'feast_clock.dart';

/// One pair of hands, always named: a household member, or anyone else by
/// the name they were given.
@immutable
sealed class FeastCookRef {
  const FeastCookRef();

  /// `{"member_id": id}` or `{"name": "Mum"}`, as `feast.cooks` stores it. A
  /// row naming neither is skipped rather than read as an unnamed helper.
  static FeastCookRef? fromJson(Object? json) {
    if (json is! Map) return null;
    final member = json['member_id'];
    if (member is String && member.isNotEmpty) return FeastMemberCook(member);
    final name = json['name'];
    if (name is String && name.trim().isNotEmpty) {
      return FeastGuestCook(name.trim());
    }
    return null;
  }

  Map<String, Object?> toJson();
}

final class FeastMemberCook extends FeastCookRef {
  const FeastMemberCook(this.memberId);

  final String memberId;

  @override
  Map<String, Object?> toJson() => {'member_id': memberId};

  @override
  bool operator ==(Object other) =>
      other is FeastMemberCook && other.memberId == memberId;

  @override
  int get hashCode => memberId.hashCode;
}

final class FeastGuestCook extends FeastCookRef {
  const FeastGuestCook(this.name);

  final String name;

  @override
  Map<String, Object?> toJson() => {'name': name};

  @override
  bool operator ==(Object other) =>
      other is FeastGuestCook && other.name == name;

  @override
  int get hashCode => name.hashCode;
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

  /// What the recipe serves as written; null when the recipe is gone.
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
  final List<FeastCookRef> cooks;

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
          servingsBase: d.servingsBase ?? 1,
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
  final double servingsBase;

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
  final List<FeastCookRef> cooks;
  final List<FeastDishPick> dishes;
  final String? scaleToRecipeId;

  /// How many are eating: the members ticked and the guests.
  int get eating => eaterIds.length + guests;

  /// The dish [scaleToRecipeId] names, while it is still on the feast.
  FeastDishPick? get scaleToDish {
    for (final d in dishes) {
      if (d.recipeId == scaleToRecipeId) return d;
    }
    return null;
  }

  /// Every dish is made for this many: everyone eating, or the Scale to
  /// dish's own servings, rounded up to a whole portion.
  int get servings {
    final dish = scaleToDish;
    if (dish == null) return eating;
    return dish.servingsBase.ceil();
  }

  /// The form's button wakes once there's a name, two dishes, someone to
  /// cook and someone to eat.
  bool get canPlan =>
      name.trim().isNotEmpty &&
      dishes.length >= 2 &&
      cooks.isNotEmpty &&
      eating > 0;

  /// [name] trimmed, and the rest as is.
  FeastDraft copyWith({
    String? name,
    String? mealSlot,
    int? eatAt,
    List<String>? eaterIds,
    int? guests,
    List<FeastCookRef>? cooks,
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
/// the dishes, who's eating, the guests, Scale to, the time or the cooks.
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
    !_sameList(before.cooks, after.cooks);

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameSet(List<String> a, List<String> b) =>
    a.toSet().length == b.toSet().length && a.toSet().containsAll(b);

/// The Scale to control's label for a dish: `Nut Roast (serves 6)`.
String feastScaleDishLabel(FeastDishPick dish) =>
    '${dish.title} (serves ${_whole(dish.servingsBase)})';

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
