/// [FeastRunRepository] over the local PowerSync SQLite.
///
/// A run and its dishes are written in one transaction, the run first so
/// the upload meets its foreign key in order; each uploads once
/// (`insertOnceTables`). A reply goes to an insert-only table: it is queued
/// for upload and never kept here. Local tables are views: plain INSERTs,
/// never an UPSERT.
library;

import 'dart:convert';

import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../domain/feast_run.dart';

const _uuid = Uuid();

class SqliteFeastRunRepository implements FeastRunRepository {
  const SqliteFeastRunRepository(
    this._db, {
    required String householdId,
    required String? memberId,
    required Future<String> Function() device,
  }) : _householdId = householdId,
       _memberId = memberId,
       _device = device;

  final SqliteConnection _db;

  /// The home stamped on the rows this writes.
  final String _householdId;

  /// Who is signed in here; null while that is not known.
  final String? _memberId;

  /// This phone, as a run names where it was asked.
  final Future<String> Function() _device;

  @override
  Stream<FeastRun?> watchLatest(String feastId) => _db
      .watch(
        // One column from each table the read takes, so a dish's progress
        // re-fires it as well as the run's; and the feast's plan, so a run
        // ready before its plan syncs is read again when the plan comes.
        'SELECT r.id, r.updated_at FROM feast_run r WHERE r.feast_id = ? '
        'UNION ALL SELECT d.id, d.updated_at FROM feast_run_dish d '
        'JOIN feast_run r ON r.id = d.run_id WHERE r.feast_id = ? '
        'UNION ALL SELECT p.id, p.updated_at FROM feast_plan p '
        'WHERE p.feast_id = ?',
        parameters: [feastId, feastId, feastId],
      )
      .asyncMap((_) => _latest(feastId));

  Future<FeastRun?> _latest(String feastId) async {
    final run = await _db.getOptional(
      // A run asked here and not yet back from the server has no
      // `created_at`: it is the newest.
      'SELECT * FROM feast_run WHERE feast_id = ? AND deleted_at IS NULL '
      'ORDER BY created_at IS NULL DESC, created_at DESC, id DESC LIMIT 1',
      [feastId],
    );
    if (run == null) return null;
    final dishes = await _db.getAll(
      'SELECT * FROM feast_run_dish WHERE run_id = ? AND deleted_at IS NULL '
      'ORDER BY idx',
      [run['id']],
    );
    return FeastRun.fromRows(Map<String, Object?>.from(run), [
      for (final d in dishes) Map<String, Object?>.from(d),
    ]);
  }

  @override
  Future<String> start(FeastRunRequest request) async {
    final id = _uuid.v4();
    final device = await _device();
    await _db.writeTransaction((tx) async {
      // Only the columns a phone may insert (0069's grants): everything
      // else, the times included, is the server's, and comes back by sync.
      await tx.execute(
        'INSERT INTO feast_run (id, household_id, feast_id, fingerprint, '
        'inputs, requested_by, requested_device) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          id,
          _householdId,
          request.feastId,
          request.fingerprint,
          jsonEncode(request.inputs),
          _memberId,
          device,
        ],
      );
      for (final (i, d) in request.dishes.indexed) {
        await tx.execute(
          'INSERT INTO feast_run_dish (id, household_id, run_id, idx, dish, '
          'title, recipe_id, payload) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            _uuid.v5(Namespace.url.value, 'ansi:feast_run_dish:$id:$i'),
            _householdId,
            id,
            i,
            d.dish,
            d.title,
            d.recipeId,
            jsonEncode(d.payload),
          ],
        );
      }
    });
    return id;
  }

  @override
  Future<void> reply(
    String runId,
    FeastReplyKind kind, {
    String? toolUseId,
    String? answer,
    int? round,
  }) async {
    final device = await _device();
    await _db.execute(
      'INSERT INTO feast_run_reply (id, household_id, run_id, kind, '
      'tool_use_id, round, answer, member_id, device) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _uuid.v4(),
        _householdId,
        runId,
        kind.wire,
        toolUseId,
        round,
        answer,
        _memberId,
        device,
      ],
    );
  }
}
