/// [MadeBatchRepository] over the local PowerSync SQLite, and the read the
/// cook plan and the shop share ([loadMadeBatches]).
///
/// The watch query selects a column from every table it joins: SQLite drops a
/// LEFT JOIN with no selected column, and that table then never re-fires the
/// watch.
library;

import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../../../core/week_shape.dart';
import '../domain/made_batch.dart';
import '../domain/made_batch_repository.dart';

/// Every live batch made ahead, oldest first. A recipe deleted since still
/// gives its batch a title: the jar is on the shelf whatever became of it.
Future<List<MadeBatch>> loadMadeBatches(SqliteReadContext db) async => [
  for (final row in await db.getAll(
    'SELECT mb.id, mb.recipe_id, mb.batches, mb.made_on, mb.gone_at, '
    'r.title, r.keeps_for_days FROM made_batch mb '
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

class SqliteMadeBatchRepository implements MadeBatchRepository {
  const SqliteMadeBatchRepository(this._db, {required String householdId})
    : _householdId = householdId;

  final SqliteConnection _db;
  final String _householdId;

  static String _now() => DateTime.now().toUtc().toIso8601String();

  @override
  Stream<List<MadeBatch>> watchMadeBatches() => _db
      .watch(
        'SELECT mb.id, r.id FROM made_batch mb '
        'LEFT JOIN recipe r ON r.id = mb.recipe_id LIMIT 1',
      )
      .asyncMap((_) => loadMadeBatches(_db));

  @override
  Future<String> makeBatch({
    required String recipeId,
    required double batches,
    required DateTime madeOn,
  }) => insertMadeBatch(
    _db,
    householdId: _householdId,
    recipeId: recipeId,
    batches: batches,
    madeOn: madeOn,
  );

  @override
  Future<void> setBatchSize(String id, double batches) async {
    if (!(batches > 0)) throw ArgumentError.value(batches, 'batches');
    await _set(id, 'batches', batches);
  }

  @override
  Future<void> removeBatch(String id) => _set(id, 'deleted_at', _now());

  @override
  Future<void> restoreBatch(String id) => _set(id, 'deleted_at', null);

  @override
  Future<void> finishBatch(String id) => _set(id, 'gone_at', _now());

  @override
  Future<void> unfinishBatch(String id) => _set(id, 'gone_at', null);

  Future<void> _set(String id, String column, Object? value) => _db.execute(
    'UPDATE made_batch SET $column = ?, updated_at = ? WHERE id = ?',
    [value, _now(), id],
  );
}
