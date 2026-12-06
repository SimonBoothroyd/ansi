/// A no-op [PlanningRepository] for widget tests that need the roster (and,
/// since plan 0027, its portion factors) but not the week.
///
/// Subclass and override what the test exercises. The roster is what
/// `members()` and `watchMembers()` hand out; `setPortionFactor` records the
/// write and re-emits the roster with the new factor, so a sheet that reads
/// `membersProvider` sees its own write land the way it does on the phone.
library;

import 'dart:async';

import 'package:ansi/core/units/macros.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/ingredients/domain/default_amount.dart';
import 'package:ansi/features/planning/domain/plan_change.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/domain/planning_repository.dart';

class FakePlanningRepository implements PlanningRepository {
  FakePlanningRepository([List<Member> roster = const []])
    : roster = [...roster];

  List<Member> roster;

  /// Every `(memberId, factor)` handed to [setPortionFactor], in order.
  final factorWrites = <(String, double)>[];

  final _roster = StreamController<List<Member>>.broadcast();

  @override
  Stream<WeekPlan?> watchWeek(DateTime weekStart) => Stream.value(null);

  @override
  Future<WeekPlan?> mostRecentWeekBefore(DateTime weekStart) async => null;

  @override
  Stream<List<Member>> watchMembers() async* {
    yield roster;
    yield* _roster.stream;
  }

  @override
  Future<void> setPortionFactor(String memberId, double factor) async {
    factorWrites.add((memberId, factor));
    roster = [
      for (final m in roster)
        if (m.id == memberId) m.copyWith(portionFactor: factor) else m,
    ];
    _roster.add(roster);
  }

  /// Every `(memberId, eats)` handed to [setEatsByDefault], in order.
  final eatsWrites = <(String, bool)>[];

  @override
  Future<void> setEatsByDefault(String memberId, {required bool eats}) async {
    eatsWrites.add((memberId, eats));
    roster = [
      for (final m in roster)
        if (m.id == memberId) m.copyWith(eatsByDefault: eats) else m,
    ];
    _roster.add(roster);
  }

  @override
  Stream<Map<String, DateTime>> watchLastPlanned() => Stream.value(const {});

  /// Every ingredient meal added through [addIngredientEntry], in order — the
  /// snack door's writes, for tests that assert what the picker wrote.
  final ingredientEntries =
      <
        ({
          int dayOfWeek,
          String mealSlot,
          String ingredientId,
          double? quantity,
          Unit? unit,
          String? measureId,
          List<String> eaterIds,
        })
      >[];

  /// Every recipe meal handed to [addEntry], in order.
  final recipeEntries =
      <({int dayOfWeek, String recipeId, int? portions, String? cooking})>[];

  @override
  Future<String> addEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String recipeId,
    required List<String> eaterIds,
    int? portions,
    String? cooking,
  }) async {
    recipeEntries.add((
      dayOfWeek: dayOfWeek,
      recipeId: recipeId,
      portions: portions,
      cooking: cooking,
    ));
    return 'e';
  }

  @override
  Future<String> addIngredientEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String ingredientId,
    required List<String> eaterIds,
    double? quantity,
    Unit? unit,
    String? measureId,
    int? portions,
  }) async {
    ingredientEntries.add((
      dayOfWeek: dayOfWeek,
      mealSlot: mealSlot,
      ingredientId: ingredientId,
      quantity: quantity,
      unit: unit,
      measureId: measureId,
      eaterIds: eaterIds,
    ));
    return 'i';
  }

  /// Every meal eaten out added through [addOutEntry], in order — the third
  /// answer's writes, for tests that assert what the confirm sheet wrote.
  final outEntries =
      <
        ({
          int dayOfWeek,
          String mealSlot,
          String label,
          Macros? macros,
          List<String> eaterIds,
          int? portions,
        })
      >[];

  @override
  Future<String> addOutEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String label,
    required List<String> eaterIds,
    Macros? macros,
    int? portions,
  }) async {
    outEntries.add((
      dayOfWeek: dayOfWeek,
      mealSlot: mealSlot,
      label: label,
      macros: macros,
      eaterIds: eaterIds,
      portions: portions,
    ));
    return 'o';
  }

  @override
  Future<void> setEaters(String entryId, List<String> eaterIds) async {}

  @override
  Future<void> setPortions(String entryId, int? portions) async {}

  /// Every entry handed to [cookFreshInstead], in order.
  final cookedFresh = <String>[];

  @override
  Future<void> cookFreshInstead(String entryId) async =>
      cookedFresh.add(entryId);

  /// Every `(entryId, cooking)` handed to [eatFromLeftoverAgain], in order.
  final eatenFromLeftoverAgain = <(String, String)>[];

  @override
  Future<void> eatFromLeftoverAgain(
    String entryId, {
    required String cooking,
  }) async => eatenFromLeftoverAgain.add((entryId, cooking));

  /// Every `(entryId, mealSlot)` handed to [setMealSlot], in order.
  final slotWrites = <(String, String)>[];

  @override
  Future<void> setMealSlot(String entryId, String mealSlot) async {
    slotWrites.add((entryId, mealSlot));
  }

  @override
  Future<void> removeEntry(String entryId) async {}

  /// Every entry id handed to [restoreEntry], in order.
  final restores = <String>[];

  @override
  Future<void> restoreEntry(String entryId) async => restores.add(entryId);

  /// Every `(entryId, memberId, eatenAt)` handed to [setMealEaten], in order.
  final eatenWrites = <(String, String, DateTime?)>[];

  @override
  Future<void> setMealEaten(
    String entryId, {
    required String memberId,
    required DateTime? eatenAt,
  }) async => eatenWrites.add((entryId, memberId, eatenAt));

  /// Every `(entryId, memberId, meal)` handed to [setInstead], in order.
  final insteadWrites = <(String, String, InsteadMeal?)>[];

  @override
  Future<void> setInstead(
    String entryId, {
    required String memberId,
    required InsteadMeal? meal,
  }) async => insteadWrites.add((entryId, memberId, meal));

  @override
  Future<CopyLastWeekResult> copyLastWeek(DateTime weekStart) async =>
      (meals: 0, variantsLeftBehind: const <VariantLeftBehind>[]);

  /// Every change set handed to [applyPlanChanges], in order.
  final changeSets = <List<PlanChange>>[];

  @override
  Future<void> applyPlanChanges(List<PlanChange> changes) async {
    changeSets.add(changes);
  }

  /// What [lastIngredientAmount] answers, by ingredient id.
  final lastAmounts = <String, LastAmount>{};

  @override
  Future<LastAmount?> lastIngredientAmount(String ingredientId) async =>
      lastAmounts[ingredientId];
}
