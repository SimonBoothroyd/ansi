/// The feasts on the Week, their plans, and the home's kitchen: the
/// persistence contracts. Pure Dart.
library;

import 'package:meta/meta.dart';

import 'feast.dart';
import 'feast_live.dart';
import 'feast_plan.dart';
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

  /// Takes the feast and its dishes off the Week.
  Future<RemovedFeast> removeFeast(String feastId);

  /// Puts back what [removeFeast] took: the feast and the dishes that went
  /// with it, and no dish removed before.
  Future<void> restoreFeast(RemovedFeast removed);

  /// The feast's plan record, live; null before anything was saved.
  Stream<FeastPlanRecord?> watchPlan(String feastId);

  Future<FeastPlanRecord?> loadPlan(String feastId);

  /// What the kitchen has done to the feast's current plan, live: what has
  /// started and is ticked, what moved, and the cooks' edits. Those made on
  /// an earlier plan are not read, so a plan made again starts with none.
  Stream<FeastLive> watchLive(String feastId);

  /// Writes what one tap says on the current plan, made at [at]: a tick for
  /// each task it finishes, a start for each it starts, and the slip it
  /// costs, together. One row per feast and task, so two phones making one
  /// tap write one row of each.
  Future<void> tap(String feastId, FeastTap tap, {required DateTime at});

  /// Takes [tap] back: its ticks, its starts and its slip.
  Future<void> untap(String feastId, FeastTap tap);

  /// Makes [taskId]'s timer [minutes] longer (shorter when negative) on the
  /// current plan, everywhere: *+1 min*. One row per press, so two phones
  /// pressing at once both count. [move] is what it costs the rest of the
  /// plan. Returns the press's id, for [undoExtend].
  Future<String> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
    FeastTap? move,
  });

  /// Takes back the press [id], and what it moved.
  Future<void> undoExtend(String id);

  /// Changes the current plan by hand: each task of [changes] as it is now
  /// to be (null to take it out), before any nudge or extra minute, and
  /// dinner at [serveAt] if that moved. A row of its own, never merged into
  /// the plan. Returns the edit's id, for [undoEdit].
  Future<String> edit(
    String feastId, {
    required Map<String, FeastTask?> changes,
    required DateTime at,
    int? serveAt,
  });

  /// Takes back the edit [id].
  Future<void> undoEdit(String id);
}

abstract interface class HomeKitchenRepository {
  /// This home's kitchen, live; null until it is set (or unreadable).
  Stream<HomeKitchen?> watchKitchen();

  Future<HomeKitchen?> loadKitchen();

  Future<void> setKitchen(HomeKitchen kitchen);

  /// This home's name (`Oak Road`), live.
  Stream<String?> watchHomeName();
}
