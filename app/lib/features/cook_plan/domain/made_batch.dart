/// A recipe made ahead: a jar on the shelf, on a day with nobody eating it.
/// Pure Dart.
///
/// Its day's week cooks it and buys for it. From that day until somebody says
/// it is all gone, another recipe's line for the same recipe is taken from it,
/// with nothing to cook or buy. What is left in it is an estimate
/// (`jar_count.dart`), and nothing has to confirm that it was made.
library;

import 'package:meta/meta.dart';

import '../../recipes/domain/component_math.dart' show YieldDenomination;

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
    this.yields = const [],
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

  /// What one batch of the recipe makes, each way it is said.
  final List<YieldDenomination> yields;

  /// The last day it is in date, null when the recipe does not say how long
  /// it keeps.
  DateTime? get goodTill => goodTillOf(madeOn, keepsForDays);

  /// Whether it can be used on [day]: made by then, and not yet gone. A dish
  /// [cooked] on the day it went was the one that finished it.
  bool onHandOn(DateTime day, {bool cooked = false}) {
    final on = _dateOnly(day);
    final gone = goneOn;
    return !madeOn.isAfter(on) &&
        (gone == null || on.isBefore(gone) || (cooked && on == gone));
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
      other.goneOn == goneOn &&
      other.yields.length == yields.length &&
      other.yields.indexed.every((y) => y.$2 == yields[y.$1]);

  @override
  int get hashCode => Object.hash(
    id,
    recipeId,
    title,
    batches,
    madeOn,
    keepsForDays,
    goneOn,
    Object.hashAll(yields),
  );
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

/// The jars a dish cooked on [day] is made with, in the order they are used:
/// in date before past it, then the oldest. [cooked] as in
/// [MadeBatch.onHandOn].
List<MadeBatch> jarsFor(
  Iterable<MadeBatch> jars,
  String recipeId,
  DateTime day, {
  bool cooked = false,
}) =>
    [
      for (final jar in jars)
        if (jar.recipeId == recipeId && jar.onHandOn(day, cooked: cooked)) jar,
    ]..sort((a, b) {
      final past = a.pastDateOn(day);
      if (past != b.pastDateOn(day)) return past ? 1 : -1;
      final age = a.madeOn.compareTo(b.madeOn);
      // The id settles two made the same day, so every phone names one jar.
      return age != 0 ? age : a.id.compareTo(b.id);
    });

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
