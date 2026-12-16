/// [FeastConversationStore] over a local-only table of the PowerSync
/// database: kept on this phone across restarts, never uploaded, and
/// cleared with everything else on sign-out. A turn is paid for on the
/// phone that asked for it, so the conversation stays there.
library;

import 'dart:convert';

import 'package:sqlite_async/sqlite_async.dart';

import '../domain/feast_collation.dart';

class SqliteFeastConversationStore implements FeastConversationStore {
  const SqliteFeastConversationStore(
    this._db, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  final SqliteConnection _db;
  final DateTime Function() _clock;

  @override
  Future<FeastConversation?> load(String feastId) async {
    final row = await _db.getOptional(
      'SELECT state FROM feast_conversation WHERE id = ?',
      [feastId],
    );
    final text = row?['state'];
    if (text is! String) return null;
    try {
      final decoded = jsonDecode(text);
      return decoded is Map
          ? FeastConversation.fromJson(Map<String, Object?>.from(decoded))
          : null;
    } on Object {
      // A conversation this build cannot read starts again rather than
      // stopping the feast from being planned.
      return null;
    }
  }

  @override
  Future<void> save(String feastId, FeastConversation conversation) =>
      _db.writeTransaction((tx) async {
        final state = jsonEncode(conversation.toJson());
        final now = _clock().toUtc().toIso8601String();
        final there = await tx.getOptional(
          'SELECT id FROM feast_conversation WHERE id = ?',
          [feastId],
        );
        if (there == null) {
          await tx.execute(
            'INSERT INTO feast_conversation (id, feast_id, state, updated_at) '
            'VALUES (?, ?, ?, ?)',
            [feastId, feastId, state, now],
          );
        } else {
          await tx.execute(
            'UPDATE feast_conversation SET state = ?, updated_at = ? '
            'WHERE id = ?',
            [state, now, feastId],
          );
        }
      });

  @override
  Future<void> clear(String feastId) =>
      _db.execute('DELETE FROM feast_conversation WHERE id = ?', [feastId]);
}
