/// A feast's runs on the real PowerSync schema: what a phone asks with, how
/// it reads back what the server wrote, and a cook's replies.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/data/feast_run_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../helpers/test_db.dart';

const _home = 'home-1';

/// What 0069 lets a phone insert; the rest of each row is the server's.
const _runInsert = {
  'id',
  'household_id',
  'feast_id',
  'fingerprint',
  'inputs',
  'requested_by',
  'requested_device',
  'deleted_at',
};
const _dishInsert = {
  'id',
  'household_id',
  'run_id',
  'idx',
  'dish',
  'title',
  'recipe_id',
  'payload',
  'deleted_at',
};
const _replyInsert = {
  'id',
  'household_id',
  'run_id',
  'kind',
  'tool_use_id',
  'round',
  'answer',
  'member_id',
  'device',
  'deleted_at',
};

const _fingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

FeastRunRequest _request() => const FeastRunRequest(
  feastId: 'f-1',
  fingerprint: _fingerprint,
  inputs: {'title': 'Christmas dinner', 'dishes': 2},
  dishes: [
    (
      dish: 'roast',
      title: 'Nut Roast',
      recipeId: 'r-roast',
      payload: {'dish': 'roast'},
    ),
    (
      dish: 'gravy',
      title: 'Gravy',
      recipeId: 'r-gravy',
      payload: {'dish': 'gravy'},
    ),
  ],
);

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late SqliteFeastRunRepository runs;

  setUp(() async {
    (db, dir) = await openTestDb();
    await drainCrudQueue(db);
    runs = SqliteFeastRunRepository(
      db,
      householdId: _home,
      memberId: 'm-ada',
      device: () async => 'phone-a',
    );
  });

  tearDown(() => closeTestDb(db, dir));

  test('asking writes the run first, then its dishes, with only what a '
      'phone may insert', () async {
    final id = await runs.start(_request());
    final ops = await queuedCrudOps(db);
    expect(
      [for (final o in ops) o['type']],
      ['feast_run', 'feast_run_dish', 'feast_run_dish'],
    );
    for (final o in ops) {
      final columns = {...(o['data'] as Map).keys, 'id'};
      final allowed = o['type'] == 'feast_run' ? _runInsert : _dishInsert;
      expect(
        allowed.containsAll(columns),
        isTrue,
        reason: '${o['type']} uploads ${columns.difference(allowed)}',
      );
    }
    final run = ops.first['data'] as Map;
    expect(run['requested_by'], 'm-ada');
    expect(run['requested_device'], 'phone-a');
    expect(jsonDecode(run['inputs'] as String), {
      'title': 'Christmas dinner',
      'dishes': 2,
    });
    final dish = ops[1]['data'] as Map;
    expect(dish['run_id'], id);
    expect(dish['idx'], 0);
    expect(jsonDecode(dish['payload'] as String), {'dish': 'roast'});

    // Read back before the server has it: queued, its dishes waiting.
    final latest = await runs.watchLatest('f-1').first;
    expect(latest!.id, id);
    expect(latest.status, FeastRunStatus.queued);
    expect(latest.dishes.map((d) => d.title), ['Nut Roast', 'Gravy']);
    expect(
      latest.dishes.map((d) => d.progress),
      everyElement(FeastDishProgress.waiting),
    );
  });

  test('the newest run is read, with what the server wrote', () async {
    await db.execute(
      'INSERT INTO feast_run (id, household_id, feast_id, fingerprint, '
      'status, round, spent_usd, carried_usd, cap_usd, question, answers, '
      'best_violations, error, requested_by, started_at, planning_started_at, '
      'created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'run-old',
        _home,
        'f-1',
        'b' * 64,
        'stopped',
        1,
        0.5,
        0,
        5,
        null,
        '[]',
        null,
        jsonEncode({'message': 'Couldn’t reach Claude.', 'code': 'x'}),
        'm-ada',
        null,
        null,
        '2026-12-20T09:00:00Z',
      ],
    );
    await db.execute(
      'INSERT INTO feast_run (id, household_id, feast_id, fingerprint, '
      'status, round, spent_usd, carried_usd, cap_usd, question, answers, '
      'best_violations, requested_by, started_at, planning_started_at, '
      'created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'run-new',
        _home,
        'f-1',
        'a' * 64,
        'asking',
        2,
        1.25,
        0.5,
        10,
        jsonEncode({
          'tool_use_id': 'tu-2',
          'topic': 'oven',
          'question': 'Which way?',
          'options': [
            {'label': 'All at 200°', 'description': 'Together.'},
            {'label': 'Apart', 'description': ''},
          ],
        }),
        jsonEncode([
          {
            'tool_use_id': 'tu-1',
            'topic': 'timing',
            'answer': 'Eat at 14:30',
            'member_id': 'm-jun',
          },
        ]),
        jsonEncode([
          {'rule': 'ovenClash', 'message': 'Two temperatures.'},
        ]),
        'm-ada',
        '2026-12-20T10:00:00Z',
        '2026-12-20T10:01:30Z',
        '2026-12-20T10:00:00Z',
      ],
    );
    for (final (i, status, took) in [
      (1, 'done_before', null),
      (0, 'done', 42000),
    ]) {
      await db.execute(
        'INSERT INTO feast_run_dish (id, household_id, run_id, idx, dish, '
        'title, status, took_ms) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['d-$i', _home, 'run-new', i, 'd$i', 'Dish $i', status, took],
      );
    }

    final run = (await runs.watchLatest('f-1').first)!;
    expect(run.id, 'run-new');
    expect(run.status, FeastRunStatus.asking);
    expect(run.round, 2);
    expect(run.spentSoFarUsd, closeTo(1.75, 1e-9));
    expect(run.capUsd, 10);
    expect(run.question?.toolUseId, 'tu-2');
    expect(run.question?.options.map((o) => o.label), ['All at 200°', 'Apart']);
    expect(run.answers.single.memberId, 'm-jun');
    expect(run.bestViolations, ['Two temperatures.']);
    expect(run.dishes.map((d) => d.progress), [
      FeastDishProgress.done,
      FeastDishProgress.doneBefore,
    ]);
    expect(run.dishes.first.took, const Duration(seconds: 42));
    expect(run.recipesTook, const Duration(seconds: 90));

    // One asked here and not yet back from the server is newer still.
    final asked = await runs.start(_request());
    expect((await runs.watchLatest('f-1').first)!.id, asked);
    // Another feast's runs are not this one's.
    expect(await runs.watchLatest('f-2').first, isNull);
  });

  test('a dish’s progress re-reads the run', () async {
    final id = await runs.start(_request());
    final seen = await twoEmissions(
      runs.watchLatest('f-1'),
      () => db.execute(
        "UPDATE feast_run_dish SET status = 'going' WHERE run_id = ? "
        'AND idx = 0',
        [id],
      ),
    );
    expect(seen.first!.dishes.first.progress, FeastDishProgress.waiting);
    expect(seen.last!.dishes.first.progress, FeastDishProgress.going);
  });

  test('a reply is queued once and never kept on the phone', () async {
    await runs.reply(
      'run-1',
      FeastReplyKind.answer,
      toolUseId: 'tu-1',
      answer: 'All at 200°',
    );
    await runs.reply('run-1', FeastReplyKind.keepPlanning, round: 2);
    expect(await db.getAll('SELECT id FROM feast_run_reply'), isEmpty);
    final ops = await queuedCrudOps(db);
    expect([for (final o in ops) o['op']], ['PUT', 'PUT']);
    final answer = ops.first['data'] as Map;
    expect(_replyInsert.containsAll({...answer.keys}), isTrue);
    expect(answer['kind'], 'answer');
    expect(answer['tool_use_id'], 'tu-1');
    expect(answer['answer'], 'All at 200°');
    expect(answer['member_id'], 'm-ada');
    expect(answer['device'], 'phone-a');
    expect((ops.last['data'] as Map)['round'], 2);
    expect((ops.last['data'] as Map)['kind'], 'keep_planning');
  });
}
