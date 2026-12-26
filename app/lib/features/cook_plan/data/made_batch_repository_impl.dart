/// [MadeBatchRepository] over the local PowerSync SQLite.
///
/// A watch query selects a column from every table it joins: SQLite drops a
/// LEFT JOIN with no selected column, and that table then never re-fires the
/// watch.
library;

import 'package:sqlite_async/sqlite_async.dart';

import '../domain/jar_count.dart';
import '../domain/made_batch.dart';
import '../domain/made_batch_repository.dart';
import 'cook_plan_repository_impl.dart' show loadJarCounts;
import 'made_batch_store.dart';

class SqliteMadeBatchRepository implements MadeBatchRepository {
  const SqliteMadeBatchRepository(
    this._db, {
    required String householdId,
    DateTime Function() clock = DateTime.now,
  }) : _householdId = householdId,
       _clock = clock;

  final SqliteConnection _db;
  final String _householdId;

  /// The wall clock: which dishes were cooked when a correction measures
  /// what is left, and the day it is said.
  final DateTime Function() _clock;

  static String _now() => DateTime.now().toUtc().toIso8601String();

  @override
  Stream<List<MadeBatch>> watchMadeBatches() => _db
      .watch(
        'SELECT mb.id, r.id FROM made_batch mb '
        'LEFT JOIN recipe r ON r.id = mb.recipe_id LIMIT 1',
      )
      .asyncMap((_) => loadMadeBatches(_db));

  @override
  Stream<List<JarCount>> watchJarCounts({required DateTime today}) => _db
      .watch(
        // What moves a count: the jars and their corrections, the dishes that
        // use them and who ate those, the cookings they are in, and the
        // recipes, words and portion factors their amounts are read with.
        'SELECT mb.id, mbc.id, r.id, g.id, li.id, rm.id, wp.id, pe.id, me.id, '
        'c.id, cc.id, wro.id, hm.id FROM made_batch mb '
        'LEFT JOIN made_batch_change mbc ON mbc.made_batch_id = mb.id '
        'LEFT JOIN recipe r ON r.id = mb.recipe_id '
        'LEFT JOIN ingredient_group g ON g.recipe_id = r.id '
        'LEFT JOIN recipe_line_item li ON li.group_id = g.id '
        'LEFT JOIN recipe_measure rm ON 1 = 1 '
        'LEFT JOIN week_plan wp ON 1 = 1 '
        'LEFT JOIN plan_entry pe ON 1 = 1 '
        'LEFT JOIN meal_eaten me ON me.plan_entry_id = pe.id '
        'LEFT JOIN cooking c ON c.id = pe.cooking '
        'LEFT JOIN cooking_change cc ON cc.cooking_id = c.id '
        'LEFT JOIN week_recipe_line_override wro ON 1 = 1 '
        'LEFT JOIN household_member hm ON 1 = 1 LIMIT 1',
      )
      .asyncMap((_) async {
        final counted = await loadJarCounts(_db, today: today);
        return counted.counts.values.toList();
      });

  @override
  Future<void> setLeft(String id, double batches) async {
    if (!(batches >= 0)) throw ArgumentError.value(batches, 'batches');
    final now = _clock();
    // Measured against what the jar holds now, not what the page drew.
    final counted = await loadJarCounts(_db, today: now);
    final box = counted.counts[id]?.box;
    if (box == null || (batches - box).abs() < 1e-9) return;
    await insertJarChange(
      _db,
      householdId: _householdId,
      id: id,
      batches: batches - box,
      at: now,
    );
  }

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
