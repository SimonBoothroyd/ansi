/// A feast's runs on the server, through [RemoteFeastRunRepository]: what
/// each call sends, how each answer reads (the read's fixture is a real
/// `feast_planning` answer from an isolated stack), a network failure as
/// *unreachable*, a refusal as itself, the doorbell, and the Week's badge
/// read from the synced row on the real PowerSync schema.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/data/feast_run_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/test_db.dart';

const _fingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

const _feast = 'aa000000-0000-0000-0000-0000000000f1';

FeastRunRequest _request() => const FeastRunRequest(
  feastId: _feast,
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

Object? _readFixture() => jsonDecode(
  File('test/features/feast/feast_planning_read.json').readAsStringSync(),
);

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late List<(String, Map<String, Object?>)> calls;
  late Future<Object?> Function(String fn, Map<String, Object?> p) answer;
  late StreamController<FeastBell> bell;
  late RemoteFeastRunRepository runs;

  setUp(() async {
    (db, dir) = await openTestDb();
    calls = [];
    answer = (_, _) async => null;
    bell = StreamController<FeastBell>.broadcast();
    runs = RemoteFeastRunRepository(
      rpc: (fn, params) {
        calls.add((fn, params));
        return answer(fn, params);
      },
      doorbell: (_) => bell.stream,
      db: db,
      device: () async => 'phone-a',
    );
  });

  tearDown(() async {
    await bell.close();
    await closeTestDb(db, dir);
  });

  group('the read', () {
    test('a real answer reads: the feast, the run, its dishes and its '
        'question, by the server’s clock', () async {
      answer = (_, _) async => _readFixture();
      final read = await runs.read(_feast, withPlan: true);
      expect(calls.single.$1, 'feast_planning');
      expect(calls.single.$2, {'p_feast': _feast, 'p_with_plan': true});
      expect(read.now, DateTime.parse('2026-12-17T03:15:09.371365Z'));
      expect(read.gone, isFalse);
      expect(read.past, isFalse);
      expect(read.feast!.name, 'Christmas dinner');
      expect(read.feast!.eatAt, 14 * 60);
      expect(read.feast!.day, DateTime(2026, 12, 20));
      expect(read.plan, isNull);
      final run = read.run!;
      expect(run.feastId, _feast);
      expect(run.status, FeastRunStatus.asking);
      expect(run.question!.toolUseId, 'tu-1');
      expect(run.question!.options.map((o) => o.label), [
        'All at 200°',
        'One after another',
      ]);
      expect(run.dishes.single.title, 'Nut Roast');
      expect(run.dishes.single.progress, FeastDishProgress.done);
      expect(run.dishes.single.took, const Duration(seconds: 40));
      expect(run.requestedDevice, 'phone-b');
      expect(run.hasBestGo, isFalse);
      expect(run.capUsd, 5);
    });

    test('a stranger’s feast reads as gone, and no other way does', () async {
      answer = (_, _) async => {
        'now': '2026-12-17T03:15:09Z',
        'feast': null,
        'plan': null,
        'run': null,
      };
      expect((await runs.read(_feast)).gone, isTrue);
      answer = (_, _) async => {
        'now': '2026-12-17T03:15:09Z',
        'feast': {
          'id': _feast,
          'name': 'Christmas dinner',
          'day': '2026-12-20',
          'eat_at': '14:00',
          'deleted': true,
        },
      };
      expect((await runs.read(_feast)).gone, isTrue);
    });

    test('past is two days after the feast, at midnight UTC, by the '
        'server’s clock', () async {
      Map<String, Object?> at(String now) => {
        'now': now,
        'feast': {
          'id': _feast,
          'name': 'Christmas dinner',
          'day': '2026-12-20',
          'eat_at': '14:00',
          'deleted': false,
        },
      };
      answer = (_, _) async => at('2026-12-21T23:59:59Z');
      expect((await runs.read(_feast)).past, isFalse);
      answer = (_, _) async => at('2026-12-22T00:00:00Z');
      expect((await runs.read(_feast)).past, isTrue);
    });

    test('no network, no answer in time, or an unreadable answer is '
        'unreachable; a refusal is a refusal', () async {
      answer = (_, _) async => throw const SocketException('offline');
      await expectLater(runs.read(_feast), throwsA(isA<FeastUnreachable>()));
      answer = (_, _) async => throw TimeoutException('slow');
      await expectLater(runs.read(_feast), throwsA(isA<FeastUnreachable>()));
      answer = (_, _) async => 'nonsense';
      await expectLater(runs.read(_feast), throwsA(isA<FeastUnreachable>()));
      answer = (_, _) async =>
          throw const PostgrestException(message: 'upstream', code: '503');
      await expectLater(runs.read(_feast), throwsA(isA<FeastUnreachable>()));
      answer = (_, _) async => throw const PostgrestException(
        message: 'not signed in',
        code: '42501',
      );
      await expectLater(
        runs.read(_feast),
        throwsA(isA<FeastRefused>().having((e) => e.code, 'code', '42501')),
      );
    });
  });

  test('a start sends the tap’s own run id, its mode, what it replaces and '
      'this device, and reads each answer', () async {
    answer = (_, _) async => {'outcome': 'started', 'run_id': 'run-1'};
    final started = await runs.start(
      _request(),
      runId: 'run-1',
      mode: FeastStartMode.startOver,
      replace: 'run-0',
    );
    expect(started, isA<FeastStarted>());
    final (fn, params) = calls.single;
    expect(fn, 'feast_plan_start');
    expect(params['p_feast'], _feast);
    expect(params['p_run'], 'run-1');
    expect(params['p_mode'], 'start_over');
    expect(params['p_replace'], 'run-0');
    expect(params['p_device'], 'phone-a');
    expect(params['p_fingerprint'], _fingerprint);
    expect(params['p_inputs'], {'title': 'Christmas dinner', 'dishes': 2});
    expect(params['p_dishes'], [
      {
        'dish': 'roast',
        'title': 'Nut Roast',
        'recipe_id': 'r-roast',
        'payload': {'dish': 'roast'},
      },
      {
        'dish': 'gravy',
        'title': 'Gravy',
        'recipe_id': 'r-gravy',
        'payload': {'dish': 'gravy'},
      },
    ]);

    Future<FeastStartOutcome> say(Map<String, Object?> json) {
      answer = (_, _) async => json;
      return runs.start(_request(), runId: 'r', mode: FeastStartMode.plan);
    }

    expect(
      await say({'outcome': 'going', 'run_id': 'x'}),
      isA<FeastStartGoing>(),
    );
    expect(
      await say({'outcome': 'waiting', 'run_id': 'x'}),
      isA<FeastStartWaiting>(),
    );
    expect(await say({'outcome': 'planned'}), isA<FeastStartPlanned>());
    expect(await say({'outcome': 'past'}), isA<FeastStartPast>());
    expect(await say({'outcome': 'gone'}), isA<FeastStartGone>());
    await expectLater(
      say({'outcome': 'maybe'}),
      throwsA(isA<FeastUnreachable>()),
    );
  });

  test('a reply sends the tap’s own reply id and reads each answer', () async {
    answer = (_, _) async => {'outcome': 'sent'};
    final sent = await runs.reply(
      'run-1',
      FeastReplyKind.answer,
      replyId: 'reply-1',
      toolUseId: 'tu-1',
      answer: 'All at 200°',
    );
    expect(sent, isA<FeastReplySent>());
    expect(calls.single.$1, 'feast_plan_reply');
    expect(calls.single.$2, {
      'p_run': 'run-1',
      'p_reply': 'reply-1',
      'p_kind': 'answer',
      'p_tool_use_id': 'tu-1',
      'p_answer': 'All at 200°',
      'p_round': null,
      'p_device': 'phone-a',
    });
    answer = (_, _) async => {
      'outcome': 'answered',
      'by': 'm-jun',
      'answer': 'One after another',
    };
    final first = await runs.reply(
      'run-1',
      FeastReplyKind.answer,
      replyId: 'reply-2',
    );
    expect(
      first,
      isA<FeastReplyAnswered>()
          .having((a) => a.by, 'by', 'm-jun')
          .having((a) => a.answer, 'answer', 'One after another'),
    );
    answer = (_, _) async => {'outcome': 'moved', 'status': 'stopped'};
    expect(
      await runs.reply('run-1', FeastReplyKind.stop, replyId: 'reply-3'),
      isA<FeastReplyMoved>().having((m) => m.status, 'status', 'stopped'),
    );
  });

  test('the doorbell is the channel’s, passed through', () async {
    final heard = <FeastBell>[];
    final sub = runs.changes(_feast).listen(heard.add);
    bell
      ..add(FeastBell.subscribed)
      ..add(FeastBell.ring)
      ..add(FeastBell.lost);
    await pumpEventQueue();
    expect(heard, [FeastBell.subscribed, FeastBell.ring, FeastBell.lost]);
    await sub.cancel();
  });

  test('the badge is the newest synced run’s status, a replaced one '
      'skipped', () async {
    Future<void> put(String id, String status, String created) => db.execute(
      'INSERT INTO feast_run (id, household_id, feast_id, fingerprint, '
      'status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [id, 'home-1', _feast, _fingerprint, status, created, created],
    );
    expect(await runs.watchBadge(_feast).first, isNull);
    await put('r1', 'ready', '2026-12-20T10:00:00Z');
    expect(await runs.watchBadge(_feast).first, FeastRunStatus.ready);
    await put('r2', 'replaced', '2026-12-20T11:00:00Z');
    expect(await runs.watchBadge(_feast).first, FeastRunStatus.ready);
    await put('r3', 'asking', '2026-12-20T12:00:00Z');
    expect(await runs.watchBadge(_feast).first, FeastRunStatus.asking);
    expect(await runs.watchBadge('other').first, isNull);
  });

  test('the kitchen’s hint names a feast of the home being planned', () async {
    expect(await runs.watchAnyPlanning().first, isNull);
    await db.execute(
      'INSERT INTO feast (id, household_id, name, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [_feast, 'home-1', 'Christmas dinner', 'x', 'x'],
    );
    await db.execute(
      'INSERT INTO feast_run (id, household_id, feast_id, fingerprint, '
      'status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      ['r1', 'home-1', _feast, _fingerprint, 'planning', 'x', 'x'],
    );
    final hint = await runs.watchAnyPlanning().first;
    expect(hint!.feastId, _feast);
    expect(hint.name, 'Christmas dinner');
  });
}
