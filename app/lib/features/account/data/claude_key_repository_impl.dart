/// [ClaudeKeyRepository]: the status from the local `family` row, the key
/// itself through the `set-claude-key` function.
///
/// The key goes up once, in a POST body, and is never stored, synced or
/// logged on the phone. What the function did comes back by sync, as the
/// row's new status.
library;

import 'package:sqlite_async/sqlite_async.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/claude_key_repository.dart';

/// Invokes `set-claude-key` with one JSON body. A function rather than a
/// client, so a test can fake the network boundary; it throws the client's
/// [FunctionException] on a refusal.
typedef SetClaudeKeyCall = Future<void> Function(Map<String, Object?> body);

class SqliteClaudeKeyRepository implements ClaudeKeyRepository {
  const SqliteClaudeKeyRepository(
    this._db, {
    required String householdId,
    required SetClaudeKeyCall call,
  }) : _householdId = householdId,
       _call = call;

  final SqliteConnection _db;

  /// The household's id: its homes' `cookbook_id`, and the `family` row's.
  final String _householdId;
  final SetClaudeKeyCall _call;

  @override
  Stream<ClaudeKey?> watchKey() => _db
      .watch(
        'SELECT f.ai_key_state, f.ai_key_last4 FROM family f '
        'WHERE f.id = ? LIMIT 1',
        parameters: [_householdId],
      )
      .map(
        (rows) => rows.isEmpty
            ? null
            : ClaudeKey(
                state: ClaudeKeyState.fromWire(
                  rows.first['ai_key_state'] as String?,
                ),
                last4: rows.first['ai_key_last4'] as String?,
              ),
      );

  @override
  Future<void> setKey(String key) => _send({'key': key.trim()});

  @override
  Future<void> removeKey() => _send({'remove': true});

  Future<void> _send(Map<String, Object?> body) async {
    try {
      await _call(body);
    } on FunctionException catch (e) {
      final problem = ClaudeProblem.inBody(e.details);
      if (problem != null) throw ClaudeKeyException(problem);
      rethrow;
    }
  }
}
