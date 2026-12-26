/// A recipe made ahead: a jar on the shelf, on a day with nobody eating it.
/// Pure Dart.
///
/// Its day's week cooks it and buys for it. From that day until somebody says
/// it is all gone, another recipe's line for the same recipe is taken from it
/// ([jarFor]), with nothing to cook or buy. It is never counted down, and
/// nothing has to confirm that it was made.
library;

import 'package:meta/meta.dart';

/// One batch made ahead, as the household keeps it.
@immutable
class MadeBatch {
  const MadeBatch({
    required this.id,
    required this.recipeId,
    required this.title,
    required this.batches,
    required this.madeOn,
    this.keepsForDays,
    this.goneOn,
  });

  final String id;
  final String recipeId;
  final String title;

  /// How many batches of the recipe were made.
  final double batches;

  /// The day it is made.
  final DateTime madeOn;

  /// The recipe's shelf life, null when it does not say.
  final int? keepsForDays;

  /// The day it was said to be all gone, null while it is there.
  final DateTime? goneOn;

  /// The last day it is in date, null when the recipe does not say how long
  /// it keeps.
  DateTime? get goodTill => goodTillOf(madeOn, keepsForDays);

  /// Whether it can be used on [day]: made by then, and not yet gone.
  bool onHandOn(DateTime day) {
    final on = _dateOnly(day);
    return !madeOn.isAfter(on) && (goneOn == null || on.isBefore(goneOn!));
  }

  /// Whether [day] is after its date. It is still on hand.
  bool pastDateOn(DateTime day) => goodTill?.isBefore(_dateOnly(day)) ?? false;

  @override
  bool operator ==(Object other) =>
      other is MadeBatch &&
      other.id == id &&
      other.recipeId == recipeId &&
      other.title == title &&
      other.batches == batches &&
      other.madeOn == madeOn &&
      other.keepsForDays == keepsForDays &&
      other.goneOn == goneOn;

  @override
  int get hashCode =>
      Object.hash(id, recipeId, title, batches, madeOn, keepsForDays, goneOn);
}

/// [at]'s calendar day at local midnight, which every date here is.
DateTime _dateOnly(DateTime at) => DateTime(at.year, at.month, at.day);

/// The last day something made on [madeOn] is in date, or null when
/// [keepsForDays] does not say.
DateTime? goodTillOf(DateTime madeOn, int? keepsForDays) => keepsForDays == null
    ? null
    : DateTime(
        madeOn.year,
        madeOn.month,
        madeOn.day + (keepsForDays < 0 ? 0 : keepsForDays),
      );

/// The jar of [recipeId] a dish cooked on [day] is made with, or null when
/// none is on hand: the oldest still in date, else the oldest.
MadeBatch? jarFor(Iterable<MadeBatch> jars, String recipeId, DateTime day) {
  MadeBatch? best;
  for (final jar in jars) {
    if (jar.recipeId != recipeId || !jar.onHandOn(day)) continue;
    if (best == null) {
      best = jar;
      continue;
    }
    final past = jar.pastDateOn(day);
    final bestPast = best.pastDateOn(day);
    if (past != bestPast) {
      if (bestPast) best = jar;
      continue;
    }
    final age = jar.madeOn.compareTo(best.madeOn);
    // The id settles two made the same day, so every phone names one jar.
    if (age < 0 || (age == 0 && jar.id.compareTo(best.id) < 0)) best = jar;
  }
  return best;
}

/// The jars on hand on [today], soonest out of date first, the undated last.
List<MadeBatch> onHand(Iterable<MadeBatch> jars, DateTime today) =>
    [
      for (final jar in jars)
        if (jar.onHandOn(today)) jar,
    ]..sort((a, b) {
      final (x, y) = (a.goodTill, b.goodTill);
      final till = x == null
          ? (y == null ? 0 : 1)
          : (y == null ? -1 : x.compareTo(y));
      if (till != 0) return till;
      final made = a.madeOn.compareTo(b.madeOn);
      return made != 0 ? made : a.title.compareTo(b.title);
    });
