/// The feasts on the Week, their plans, and the home's kitchen: the
/// persistence contracts. Pure Dart.
library;

import 'package:meta/meta.dart';

import 'feast.dart';
import 'feast_live.dart';
import 'home_kitchen.dart';

/// A feast's current plan, as saved. The server (`feast-plan`) writes it.
@immutable
class FeastPlanRecord {
  const FeastPlanRecord({
    required this.feastId,
    this.plan,
    this.setup,
    this.fingerprint,
    this.clashes,
    this.spentUsd,
    this.plannedAt,
  });

  final String feastId;

  /// `{tasks}`, or null when nothing has been saved yet.
  final Map<String, Object?>? plan;

  /// The setup it was made and checked against.
  final Map<String, Object?>? setup;

  /// `feastFingerprint` of its inputs.
  final String? fingerprint;

  /// The checker's sentences the cook chose to keep, or null for a plan
  /// that passed.
  final List<Map<String, Object?>>? clashes;
  final double? spentUsd;
  final DateTime? plannedAt;

  bool get hasPlan => plan != null;
}

/// What [FeastRepository.removeFeast] took away, for its undo.
typedef RemovedFeast = ({String feastId, String deletedAt});

abstract interface class FeastRepository {
  /// The feasts of the week beginning [weekStart], live, with their dishes.
  Stream<List<Feast>> watchWeekFeasts(DateTime weekStart);

  /// One feast, live; null once it is gone.
  Stream<Feast?> watchFeast(String feastId);

  Future<Feast?> loadFeast(String feastId);

  /// Makes a feast on day [dayOfWeek] of the week beginning [weekStart]:
  /// its row, and a meal for each dish at the feast's slot, eaters and
  /// servings. Returns the feast's id.
  Future<String> createFeast({
    required DateTime weekStart,
    required int dayOfWeek,
    required FeastDraft draft,
  });

  /// Saves [draft] over the feast: its row, and its dishes brought in line
  /// (a dish taken off is removed, a new one added, and every one moved to
  /// the feast's slot, eaters and servings).
  Future<void> updateFeast(String feastId, FeastDraft draft);

  /// Takes the feast and its dishes off the Week.
  Future<RemovedFeast> removeFeast(String feastId);

  /// Puts back what [removeFeast] took: the feast and the dishes that went
  /// with it, and no dish removed before.
  Future<void> restoreFeast(RemovedFeast removed);

  /// The feast's plan record, live; null before anything was saved.
  Stream<FeastPlanRecord?> watchPlan(String feastId);

  Future<FeastPlanRecord?> loadPlan(String feastId);

  /// What the kitchen has done to the feast's current plan, live: its ticks
  /// and its nudges. Those made on an earlier plan are not read, so a plan
  /// made again starts with none.
  Stream<FeastLive> watchLive(String feastId);

  /// Ticks [taskId] off the current plan, as done at [at], or undoes its
  /// tick when [done] is false. One row per feast and task, so two phones
  /// ticking one job write one row.
  Future<void> setTick(
    String feastId,
    String taskId, {
    required bool done,
    required DateTime at,
  });

  /// Slides every task of the current plan not in [kept] by [minutes],
  /// later when positive. A row of its own, never merged into the plan.
  Future<void> nudge(
    String feastId, {
    required int minutes,
    required Set<String> kept,
    required DateTime at,
  });

  /// Makes [taskId]'s timer [minutes] longer (shorter when negative) on the
  /// current plan, everywhere: *+1 min*. One row per press, so two phones
  /// pressing at once both count.
  Future<void> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
  });
}

abstract interface class HomeKitchenRepository {
  /// This home's kitchen, live; null until it is set (or unreadable).
  Stream<HomeKitchen?> watchKitchen();

  Future<HomeKitchen?> loadKitchen();

  Future<void> setKitchen(HomeKitchen kitchen);

  /// This home's name (`Oak Road`), live.
  Stream<String?> watchHomeName();
}
