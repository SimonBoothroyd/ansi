/// The household's Claude key as the phone sees it: the status words, the
/// functions' error codes, and [SqliteClaudeKeyRepository] over the real
/// local schema (the `family` row is a PowerSync view like any other).
library;

import 'dart:io';

import 'package:ansi/features/account/data/claude_key_repository_impl.dart';
import 'package:ansi/features/account/domain/claude_key_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/test_db.dart';

void main() {
  group('the status line', () {
    test('says each state in its own words', () {
      expect(ClaudeKey.none.status, 'none');
      expect(
        const ClaudeKey(state: ClaudeKeyState.set, last4: 'ab12').status,
        'set · ends in ab12',
      );
      expect(
        const ClaudeKey(state: ClaudeKeyState.refused, last4: 'ab12').status,
        'refused by Anthropic',
      );
      expect(
        const ClaudeKey(state: ClaudeKeyState.noCredit).status,
        'out of credit',
      );
      expect(
        const ClaudeKey(state: ClaudeKeyState.unreadable).status,
        'paste it again',
      );
    });

    test('reads the synced word, and an unknown one as none', () {
      expect(ClaudeKeyState.fromWire('no_credit'), ClaudeKeyState.noCredit);
      expect(ClaudeKeyState.fromWire('unreadable'), ClaudeKeyState.unreadable);
      expect(ClaudeKeyState.fromWire(null), ClaudeKeyState.none);
      expect(ClaudeKeyState.fromWire('later'), ClaudeKeyState.none);
    });
  });

  test('each function code names its problem; other bodies name none', () {
    expect(ClaudeProblem.inBody({'code': 'no_key'}), ClaudeProblem.noKey);
    expect(
      ClaudeProblem.inBody({'error': 'x', 'code': 'key_refused'}),
      ClaudeProblem.refused,
    );
    expect(ClaudeProblem.inBody({'code': 'no_credit'}), ClaudeProblem.noCredit);
    expect(ClaudeProblem.inBody({'code': 'busy'}), ClaudeProblem.busy);
    expect(
      ClaudeProblem.inBody({'code': 'key_unreadable'}),
      ClaudeProblem.unreadable,
    );
    expect(ClaudeProblem.inBody({'error': 'bad page'}), isNull);
    expect(ClaudeProblem.inBody('busy'), isNull);
    expect(
      const ClaudeKeyException(ClaudeProblem.busy).toString(),
      'Claude is busy, or your Ansi workspace has reached its monthly limit. '
      'Try again in a minute, or check the limit in the Anthropic console.',
    );
  });

  group('over the local family row and set-claude-key', () {
    late PowerSyncDatabase db;
    late Directory dir;
    late List<Map<String, Object?>> sent;
    late Object? refuse;
    late SqliteClaudeKeyRepository repo;

    setUp(() async {
      (db, dir) = await openTestDb();
      sent = [];
      refuse = null;
      repo = SqliteClaudeKeyRepository(
        db,
        householdId: 'fam',
        call: (body) async {
          sent.add(body);
          if (refuse case final details?) {
            throw FunctionException(status: 400, details: details);
          }
        },
      );
    });

    tearDown(() => closeTestDb(db, dir));

    test('no row yet is unknown, not no key', () async {
      expect(await repo.watchKey().first, isNull);
    });

    test('the row is the status and the last four', () async {
      await db.execute(
        'INSERT INTO family (id, ai_key_state, ai_key_last4, updated_at) '
        'VALUES (?, ?, ?, ?)',
        ['fam', 'set', 'ab12', '2026-01-01T00:00:00Z'],
      );
      final key = await repo.watchKey().first;
      expect(key?.state, ClaudeKeyState.set);
      expect(key?.status, 'set · ends in ab12');
    });

    test('a key goes up trimmed; remove asks for its removal', () async {
      await repo.setKey('  sk-ant-xyz \n');
      await repo.removeKey();
      expect(sent, [
        {'key': 'sk-ant-xyz'},
        {'remove': true},
      ]);
    });

    test(
      'a refused key is the key problem; another failure stays as it is',
      () async {
        refuse = {'error': 'no', 'code': 'key_refused'};
        await expectLater(
          repo.setKey('sk-ant-bad'),
          throwsA(
            isA<ClaudeKeyException>().having(
              (e) => e.problem,
              'problem',
              ClaudeProblem.refused,
            ),
          ),
        );
        refuse = {'error': 'gateway'};
        await expectLater(
          repo.setKey('sk-ant-bad'),
          throwsA(isA<FunctionException>()),
        );
      },
    );
  });
}
