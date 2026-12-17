/// A feast written straight into the local tables, as `feast_save` writes it
/// on the server and sync brings it down: the row, then one meal per dish at
/// the day's end. The app never writes a feast this way (the form saves
/// through the server); tests seed with it.
library;

import 'dart:convert';

import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/planning/data/planning_repository_impl.dart'
    show getOrCreateWeekPlan;
import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

/// Writes [draft] as a feast of [householdId] on day [dayOfWeek] of the
/// week beginning [weekStart]; returns its id.
Future<String> insertFeastRows(
  SqliteConnection db, {
  required String householdId,
  required DateTime weekStart,
  required int dayOfWeek,
  required FeastDraft draft,
  String? now,
}) async {
  const uuid = Uuid();
  final id = uuid.v4();
  final at = now ?? DateTime.now().toUtc().toIso8601String();
  await db.writeTransaction((tx) async {
    final weekId = await getOrCreateWeekPlan(
      tx,
      weekKey: isoDateOf(weekStart),
      householdId: householdId,
    );
    await tx.execute(
      'INSERT INTO feast (id, household_id, week_plan_id, day_of_week, '
      'meal_slot, name, eat_at, eaters, guests, cooks, scale_to_recipe_id, '
      'created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        householdId,
        weekId,
        dayOfWeek,
        draft.mealSlot.trim(),
        draft.name.trim(),
        formatClock(draft.eatAt),
        jsonEncode(draft.eaterIds),
        draft.guests,
        feastCooksClamped(draft.cooks),
        draft.scaleToDish?.recipeId,
        at,
        at,
      ],
    );
    for (final dish in draft.dishes) {
      final order = await tx.get(
        'SELECT COALESCE(MAX(sort_order), -1) AS m FROM plan_entry '
        'WHERE week_plan_id = ? AND day_of_week = ?',
        [weekId, dayOfWeek],
      );
      await tx.execute(
        'INSERT INTO plan_entry (id, household_id, week_plan_id, '
        'day_of_week, meal_slot, recipe_id, eaters, portions, feast_id, '
        'sort_order, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          uuid.v4(),
          householdId,
          weekId,
          dayOfWeek,
          draft.mealSlot.trim(),
          dish.recipeId,
          jsonEncode(draft.eaterIds),
          draft.servings,
          id,
          (order['m'] as int) + 1,
          at,
          at,
        ],
      );
    }
  });
  return id;
}
