/// The parts of a phone following a move (`core/sync/follow.dart`), on the
/// app's real local schema:
///
/// - the person's own roster row says they live elsewhere by `lives_in` when
///   the server sends it, else by `here`;
/// - the queue uploads by hand, all of it, and a write the server refuses is
///   dropped and reported while the rest goes on;
/// - an upload that cannot go (no network, a transient server error, or a
///   connector that leaves the transaction queued) stops the upload and
///   leaves the queue whole.
library;

import 'dart:io';

import 'package:ansi/core/sync/connector.dart';
import 'package:ansi/core/sync/dropped_write.dart';
import 'package:ansi/core/sync/follow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/test_db.dart';

class _RecordingSink implements DroppedWriteSink {
  final writes = <DroppedWrite>[];

  @override
  void dropped(DroppedWrite write) => writes.add(write);
}

/// The server: keeps what lands, or refuses each write with [refuse].
class _Server implements UploadTarget {
  final landed = <String>[];

  /// Thrown at every write when set, or only at [refuseOnly]'s row.
  Exception? refuse;
  String? refuseOnly;

  void _check(String id) {
    final e = refuse;
    if (e != null && (refuseOnly == null || refuseOnly == id)) throw e;
  }

  @override
  Future<void> upsert(
    String table,
    Map<String, dynamic> row, {
    required bool ignoreDuplicates,
  }) async {
    _check(row['id'] as String);
    landed.add('$table/${row['id']}');
  }

  /// Ids already inserted: a second insert of one is the key's `23505`.
  final inserted = <String>{};

  @override
  Future<void> insert(String table, Map<String, dynamic> row) async {
    final id = row['id'] as String;
    _check(id);
    if (!inserted.add(id)) {
      throw const PostgrestException(
        message: 'duplicate key value violates unique constraint',
        code: '23505',
      );
    }
    landed.add('insert $table/$id');
  }

  @override
  Future<void> update(
    String table,
    String id,
    Map<String, dynamic> values,
  ) async {
    _check(id);
    landed.add('$table/$id');
  }

  @override
  Future<String?> idWhere(String table, Map<String, Object> key) async => null;
}

/// A connector whose upload returns without completing the transaction.
class _StuckConnector extends PowerSyncBackendConnector {
  int calls = 0;

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async => null;

  @override
  Future<void> uploadData(PowerSyncDatabase database) async => calls++;
}

void main() {
  group('livesElsewhere', () {
    test('here = 0 says the person chose another home (0062)', () {
      expect(livesElsewhere({'here': 0}, 'hh-1'), isTrue);
      expect(livesElsewhere({'here': 1}, 'hh-1'), isFalse);
    });

    test('a row synced before 0062 has no here, and reads as here', () {
      expect(livesElsewhere({'here': null, 'lives_in': null}, 'hh-1'), isFalse);
    });

    test('lives_in decides once the server sends it', () {
      expect(livesElsewhere({'lives_in': 'hh-2', 'here': 1}, 'hh-1'), isTrue);
      expect(livesElsewhere({'lives_in': 'hh-1', 'here': 0}, 'hh-1'), isFalse);
    });

    test('the signature moves with each column, so a new row is a new ask', () {
      final row = {'here': 0, 'lives_in': null, 'updated_at': 't1'};
      expect(rosterSignature(row), rosterSignature({...row}));
      expect(
        rosterSignature(row),
        isNot(rosterSignature({...row, 'updated_at': 't2'})),
      );
      expect(
        rosterSignature(row),
        isNot(rosterSignature({...row, 'lives_in': 'hh-2'})),
      );
    });
  });

  group('on the real schema', () {
    late PowerSyncDatabase db;
    late Directory dir;

    setUp(() async {
      (db, dir) = await openTestDb();
    });

    tearDown(() => closeTestDb(db, dir));

    Future<void> queue(String id) => db.execute(
      'INSERT INTO book (id, household_id, name) VALUES (?, ?, ?)',
      [id, 'hh-1', 'Book $id'],
    );

    test('the roster query reads here, lives_in and updated_at, live rows '
        'only', () async {
      await db.execute(
        'INSERT INTO household_member (id, household_id, here, lives_in, '
        'updated_at) VALUES (?, ?, ?, ?, ?)',
        ['m1', 'hh-1', 0, 'hh-2', 't1'],
      );
      final rows = await db.getAll(ownRosterRowSql, ['m1']);
      expect(rows.single['here'], 0);
      expect(rows.single['lives_in'], 'hh-2');
      expect(rows.single['updated_at'], 't1');
      expect(livesElsewhere(rows.single, 'hh-1'), isTrue);

      await db.execute(
        'UPDATE household_member SET deleted_at = ? WHERE id = ?',
        ['t2', 'm1'],
      );
      expect(await db.getAll(ownRosterRowSql, ['m1']), isEmpty);
    });

    test('the family row holds the key status the app reads', () async {
      await db.execute(
        'INSERT INTO family (id, ai_key_last4, ai_key_state, updated_at) '
        'VALUES (?, ?, ?, ?)',
        ['f1', 'ab12', 'set', 't1'],
      );
      final row = await db.get('SELECT * FROM family WHERE id = ?', ['f1']);
      expect(row['ai_key_last4'], 'ab12');
      expect(row['ai_key_state'], 'set');
    });

    test('an empty queue is up already', () async {
      final server = _Server();
      expect(await uploadQueue(db, AnsiConnector.withTarget(server)), isTrue);
      expect(server.landed, isEmpty);
    });

    test('every queued write goes up, in order', () async {
      await queue('b1');
      await queue('b2');
      final server = _Server();

      expect(await uploadQueue(db, AnsiConnector.withTarget(server)), isTrue);

      expect(server.landed, ['book/b1', 'book/b2']);
      expect(await db.getNextCrudTransaction(), isNull);
    });

    test('a write the server refuses is dropped and reported, and the rest '
        'goes on', () async {
      await queue('b1');
      await queue('b2');
      final server = _Server()
        ..refuseOnly = 'b1'
        ..refuse = const PostgrestException(
          message: 'new row violates row-level security policy',
          code: '42501',
        );
      final dropped = _RecordingSink();
      final connector = AnsiConnector.withTarget(server, onDropped: dropped);

      expect(await uploadQueue(db, connector), isTrue);

      expect(dropped.writes.single.rowId, 'b1');
      expect(dropped.writes.single.code, '42501');
      expect(server.landed, ['book/b2']);
      expect(await db.getNextCrudTransaction(), isNull);
    });

    test('a feast reply is a plain insert, and one already there is taken '
        'as sent', () async {
      Future<void> reply(String id) => db.execute(
        'INSERT INTO feast_run_reply (id, household_id, run_id, kind) '
        'VALUES (?, ?, ?, ?)',
        [id, 'hh-1', 'run-1', 'stop'],
      );
      await reply('r1');
      // Insert-only: queued for upload, never kept on the phone.
      expect(await db.getAll('SELECT id FROM feast_run_reply'), isEmpty);
      final server = _Server()..inserted.add('r1');
      final dropped = _RecordingSink();

      expect(
        await uploadQueue(
          db,
          AnsiConnector.withTarget(server, onDropped: dropped),
        ),
        isTrue,
      );
      expect(dropped.writes, isEmpty);
      expect(await db.getNextCrudTransaction(), isNull);

      await reply('r2');
      expect(await uploadQueue(db, AnsiConnector.withTarget(server)), isTrue);
      expect(server.landed, ['insert feast_run_reply/r2']);
    });

    test('no network stops the upload and keeps the queue', () async {
      await queue('b1');
      final server = _Server()
        ..refuse = const SocketException('Failed host lookup');

      expect(await uploadQueue(db, AnsiConnector.withTarget(server)), isFalse);

      expect(await queuedCrudOps(db), hasLength(1));
    });

    test('a transient server error stops the upload and keeps the '
        'queue', () async {
      await queue('b1');
      final server = _Server()
        ..refuse = const PostgrestException(message: 'timeout', code: '57014');
      final dropped = _RecordingSink();

      expect(
        await uploadQueue(
          db,
          AnsiConnector.withTarget(server, onDropped: dropped),
        ),
        isFalse,
      );

      expect(dropped.writes, isEmpty);
      expect(await queuedCrudOps(db), hasLength(1));
    });

    test('a connector that leaves the transaction queued stops the upload '
        'rather than spinning', () async {
      await queue('b1');
      final stuck = _StuckConnector();

      expect(await uploadQueue(db, stuck), isFalse);

      expect(stuck.calls, 1);
      expect(await queuedCrudOps(db), hasLength(1));
    });
  });
}
