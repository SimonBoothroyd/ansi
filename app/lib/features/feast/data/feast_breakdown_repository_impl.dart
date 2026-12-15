/// [FeastBreakdownRepository] over the local PowerSync SQLite.
///
/// A row's id follows from the household and the key, so two phones that
/// break one recipe down at once write the same row, and the connector
/// uploads it as an insert that leaves a row already there alone
/// (`insertOnceTables`): the first answer to reach the server stays, and the
/// other phone's syncs down over its own. Local tables are views, so a write
/// is a SELECT then an INSERT or UPDATE, never an UPSERT.
library;

import 'dart:convert';

import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../domain/feast_breakdown_repository.dart';

/// The row a household's breakdown under [key] is written to, on every phone.
String feastBreakdownRowId(String householdId, String key) => const Uuid().v5(
  Namespace.url.value,
  'ansi:feast_breakdown:$householdId:$key',
);

class SqliteFeastBreakdownRepository implements FeastBreakdownRepository {
  const SqliteFeastBreakdownRepository(
    this._db, {
    required String householdId,
    DateTime Function() clock = DateTime.now,
  }) : _householdId = householdId,
       _clock = clock;

  final SqliteConnection _db;

  /// The household's id: its homes' `cookbook_id`, which its recipes carry.
  final String _householdId;
  final DateTime Function() _clock;

  @override
  Future<Map<String, Object?>?> find(String key) async {
    final row = await _db.getOptional(
      'SELECT breakdown FROM feast_breakdown '
      'WHERE household_id = ? AND key = ? AND deleted_at IS NULL '
      'ORDER BY created_at, id LIMIT 1',
      [_householdId, key],
    );
    final text = row?['breakdown'];
    if (text is! String) return null;
    try {
      final decoded = jsonDecode(text);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> store(FeastBreakdownEntry entry) async {
    final id = feastBreakdownRowId(_householdId, entry.key);
    final now = _clock().toUtc().toIso8601String();
    final columns = [
      entry.recipeId,
      entry.servings,
      entry.schemaVersion,
      entry.model,
      jsonEncode(entry.breakdown),
    ];
    await _db.writeTransaction((tx) async {
      final there = await tx.getOptional(
        'SELECT deleted_at FROM feast_breakdown WHERE id = ?',
        [id],
      );
      if (there == null) {
        await tx.execute(
          'INSERT INTO feast_breakdown (id, household_id, key, recipe_id, '
          'servings, schema_version, model, breakdown, created_at, '
          'updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [id, _householdId, entry.key, ...columns, now, now],
        );
      } else if (there['deleted_at'] != null) {
        // Cleared once and asked for again: the row comes back with the
        // new answer, as an update, which the server takes.
        await tx.execute(
          'UPDATE feast_breakdown SET recipe_id = ?, servings = ?, '
          'schema_version = ?, model = ?, breakdown = ?, deleted_at = NULL, '
          'updated_at = ? WHERE id = ?',
          [...columns, now, id],
        );
      }
      // A live row is another phone's answer, or this one's: it stays.
    });
  }
}
