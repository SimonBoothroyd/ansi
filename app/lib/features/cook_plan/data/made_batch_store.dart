/// The batches made ahead in the local SQLite, as the cook plan, the shop, the
/// plan card and [MadeBatchRepository] share them.
library;

import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../../../core/units/units.dart';
import '../../../core/week_shape.dart';
import '../../recipes/domain/component_math.dart';
import '../domain/jar_count.dart';
import '../domain/made_batch.dart';
import '../domain/made_batch_repository.dart' show MadeBatchRepository;

/// Every live batch made ahead, oldest first. A recipe deleted since still
/// gives its batch a title: the jar is on the shelf whatever became of it.
Future<List<MadeBatch>> loadMadeBatches(SqliteReadContext db) async => [
  for (final row in await db.getAll(
    'SELECT mb.id, mb.recipe_id, mb.batches, mb.made_on, mb.gone_at, '
    'r.title, r.keeps_for_days, r.yield_qty, r.yield_unit, r.yield_qty_2, '
    'r.yield_unit_2 FROM made_batch mb '
    'JOIN recipe r ON r.id = mb.recipe_id '
    'WHERE mb.deleted_at IS NULL ORDER BY mb.made_on, mb.id',
  ))
    if (DateTime.tryParse(row['made_on'] as String? ?? '') case final madeOn?)
      MadeBatch(
        id: row['id'] as String,
        recipeId: row['recipe_id'] as String,
        title: row['title'] as String,
        batches: (row['batches'] as num?)?.toDouble() ?? 1,
        madeOn: DateTime(madeOn.year, madeOn.month, madeOn.day),
        keepsForDays: row['keeps_for_days'] as int?,
        goneOn: _localDay(row['gone_at'] as String?),
        yields: yieldDenominations(
          (row['yield_qty'] as num?)?.toDouble(),
          unitById(row['yield_unit'] as String? ?? ''),
          (row['yield_qty_2'] as num?)?.toDouble(),
          unitById(row['yield_unit_2'] as String? ?? ''),
        ),
      ),
];

/// The household's day of a stored instant.
DateTime? _localDay(String? instant) {
  final at = instant == null ? null : DateTime.tryParse(instant)?.toLocal();
  return at == null ? null : DateTime(at.year, at.month, at.day);
}

/// Inserts one batch through [db], a transaction or the database, and returns
/// its id.
Future<String> insertMadeBatch(
  SqliteWriteContext db, {
  required String householdId,
  required String recipeId,
  required double batches,
  required DateTime madeOn,
}) async {
  if (!(batches > 0)) throw ArgumentError.value(batches, 'batches');
  final id = const Uuid().v4();
  final now = DateTime.now().toUtc().toIso8601String();
  await db.execute(
    'INSERT INTO made_batch (id, household_id, recipe_id, batches, made_on, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
    [id, householdId, recipeId, batches, isoDateOf(madeOn), now, now],
  );
  return id;
}

/// Says [id] is all gone through [db]; false, writing nothing, when it is
/// already gone or was taken off its day.
Future<bool> finishMadeBatch(SqliteWriteContext db, String id) async {
  final there = await db.getOptional(
    'SELECT id FROM made_batch '
    'WHERE id = ? AND deleted_at IS NULL AND gone_at IS NULL',
    [id],
  );
  if (there == null) return false;
  final now = DateTime.now().toUtc().toIso8601String();
  await db.execute(
    'UPDATE made_batch SET gone_at = ?, updated_at = ? WHERE id = ?',
    [now, now, id],
  );
  return true;
}

/// Every correction to what is left in a jar, on the day it was said.
Future<List<JarChange>> loadJarChanges(SqliteReadContext db) async => [
  for (final row in await db.getAll(
    'SELECT made_batch_id, batches, created_at FROM made_batch_change '
    'WHERE deleted_at IS NULL ORDER BY created_at, id',
  ))
    if (_localDay(row['created_at'] as String?) case final day?)
      (
        batchId: row['made_batch_id'] as String,
        day: day,
        batches: (row['batches'] as num?)?.toDouble() ?? 0,
      ),
];

/// Says there are [batches] more (or, negative, fewer) in jar [id].
Future<void> insertJarChange(
  SqliteWriteContext db, {
  required String householdId,
  required String id,
  required double batches,
  required DateTime at,
}) {
  final now = at.toUtc().toIso8601String();
  return db.execute(
    'INSERT INTO made_batch_change (id, household_id, made_batch_id, batches, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)',
    [const Uuid().v4(), householdId, id, batches, now, now],
  );
}
