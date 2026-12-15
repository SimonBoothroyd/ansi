/// The breakdown cache on the real PowerSync schema: what a write queues for
/// upload, what a read finds, and two phones caching one recipe at once.
library;

import 'dart:io';

import 'package:ansi/core/sync/connector.dart';
import 'package:ansi/features/feast/data/feast_breakdown_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast_breakdown_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../helpers/test_db.dart';

const _household = 'fam-1';
final _key = 'a' * 64;

FeastBreakdownEntry _entry(String label, {String? key}) => (
  key: key ?? _key,
  recipeId: 'r-gravy',
  servings: 6,
  schemaVersion: 1,
  model: 'claude-opus-5-5',
  breakdown: {
    'dish': 'gravy',
    'tasks': [
      {'id': 'gravy-1', 'label': label},
    ],
  },
);

String? _label(Map<String, Object?>? breakdown) =>
    ((breakdown?['tasks'] as List?)?.single as Map?)?['label'] as String?;

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late SqliteFeastBreakdownRepository repo;

  setUp(() async {
    (db, dir) = await openTestDb();
    repo = SqliteFeastBreakdownRepository(
      db,
      householdId: _household,
      clock: () => DateTime.utc(2026, 12, 25, 9),
    );
  });
  tearDown(() => closeTestDb(db, dir));

  test('a stored breakdown is found under its key, and only there', () async {
    expect(await repo.find(_key), isNull);
    await repo.store(_entry('Make the gravy'));
    expect(_label(await repo.find(_key)), 'Make the gravy');
    expect(await repo.find('b' * 64), isNull);
  });

  test('another household does not read it', () async {
    await repo.store(_entry('Make the gravy'));
    final theirs = SqliteFeastBreakdownRepository(db, householdId: 'fam-2');
    expect(await theirs.find(_key), isNull);
  });

  test('the write queues one whole row, under the derived id', () async {
    await repo.store(_entry('Make the gravy'));
    final op = (await queuedCrudOps(db)).single;
    expect(op['op'], 'PUT');
    expect(op['type'], 'feast_breakdown');
    expect(op['id'], feastBreakdownRowId(_household, _key));
    final data = op['data'] as Map<String, dynamic>;
    expect(data['household_id'], _household);
    expect(data['key'], _key);
    expect(data['recipe_id'], 'r-gravy');
    expect(data['servings'], 6);
    expect(data['schema_version'], 1);
    expect(data['model'], 'claude-opus-5-5');
    expect(data['created_at'], '2026-12-25T09:00:00.000Z');
    expect(data['breakdown'], isA<String>());
  });

  test('a key cached already keeps its answer, and queues nothing', () async {
    await repo.store(_entry('First answer'));
    await drainCrudQueue(db);
    await repo.store(_entry('Second answer'));
    expect(_label(await repo.find(_key)), 'First answer');
    expect(await queuedCrudOps(db), isEmpty);
  });

  test('a cleared row comes back with the new answer, as an update', () async {
    await repo.store(_entry('First answer'));
    await drainCrudQueue(db);
    final id = feastBreakdownRowId(_household, _key);
    await db.execute('UPDATE feast_breakdown SET deleted_at = ? WHERE id = ?', [
      '2026-12-26T00:00:00Z',
      id,
    ]);
    expect(await repo.find(_key), isNull);
    await drainCrudQueue(db);

    await repo.store(_entry('Asked again'));
    expect(_label(await repo.find(_key)), 'Asked again');
    final op = (await queuedCrudOps(db)).single;
    expect(op['op'], 'PATCH');
    expect(op['id'], id);
    expect((op['data'] as Map)['deleted_at'], isNull);
  });

  group('two phones caching one recipe at once', () {
    late PowerSyncDatabase other;
    late Directory otherDir;

    setUp(() async => (other, otherDir) = await openTestDb());
    tearDown(() => closeTestDb(other, otherDir));

    test('write one row, and the first answer up stays', () async {
      final phoneA = repo;
      final phoneB = SqliteFeastBreakdownRepository(
        other,
        householdId: _household,
      );
      await Future.wait([
        phoneA.store(_entry('From phone A')),
        phoneB.store(_entry('From phone B')),
      ]);
      final a = (await queuedCrudOps(db)).single;
      final b = (await queuedCrudOps(other)).single;
      expect(a['id'], b['id'], reason: 'one household, one key, one row');
      expect([a['op'], b['op']], ['PUT', 'PUT']);

      // The server, as the connector uploads to it: an insert that leaves a
      // row already there alone.
      expect(insertOnceTables, contains('feast_breakdown'));
      final server = <String, Map<String, dynamic>>{};
      for (final op in [a, b]) {
        server.putIfAbsent(
          op['id'] as String,
          () => op['data'] as Map<String, dynamic>,
        );
      }
      expect(server, hasLength(1));
      expect(server.values.single['breakdown'], contains('From phone A'));
    });

    test('another household is another row', () {
      expect(
        feastBreakdownRowId('fam-2', _key),
        isNot(feastBreakdownRowId(_household, _key)),
      );
    });
  });
}
