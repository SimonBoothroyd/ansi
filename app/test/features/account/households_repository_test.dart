/// [RpcHouseholdsRepository]: what each household function's answer becomes,
/// which server errors are refusals the person can act on, and that Start
/// and Join are one atomic call each.
library;

import 'package:ansi/features/account/data/households_repository_impl.dart';
import 'package:ansi/features/account/domain/households_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `my_household()` for Oak Road (Sam, Wren) and Lisbon (Wren, away).
final _twoHomes = {
  'homes': [
    {
      'id': 'oak',
      'name': 'Oak Road',
      'currency': 'USD',
      'week_starts_on': 7,
      'members': [
        {'id': 'm-sam', 'name': 'Sam', 'here': true},
        {'id': 'm-wren', 'name': 'Wren', 'here': false, 'me': true},
      ],
    },
    {
      'id': 'lis',
      'name': 'Lisbon',
      'currency': 'EUR',
      'week_starts_on': 1,
      'members': [
        {'id': 'm-wren2', 'name': 'Wren', 'here': true, 'me': true},
      ],
    },
  ],
  'key': {'state': 'set', 'last4': 'ab12'},
};

void main() {
  late List<(String, Map<String, Object?>)> calls;
  late Object? Function(String fn, Map<String, Object?> params) answer;

  RpcHouseholdsRepository repo() => RpcHouseholdsRepository((fn, params) async {
    calls.add((fn, params));
    return answer(fn, params);
  });

  setUp(() {
    calls = [];
    answer = (_, _) => null;
  });

  test(
    'the household reads its homes, their money and who lives where',
    () async {
      answer = (_, _) => _twoHomes;
      final household = await repo().household();

      expect(calls.single.$1, 'my_household');
      expect(household.name, 'Oak Road · Lisbon');
      expect(household.homes.first.weekStartsOn, 7);
      expect(household.homes.last.currency, 'EUR');
      expect(household.homes.first.livingHere, ['Sam']);
      expect(household.homes.last.members.single.me, isTrue);
      expect(household.others, ['Sam'], reason: 'both Wren rows are hers');
    },
  );

  test('a move asks the server for the home', () async {
    answer = (_, _) => 'lis';
    expect(await repo().moveTo('lis'), 'lis');
    expect(calls.single.$1, 'switch_household');
    expect(calls.single.$2, {'p_household_id': 'lis'});
  });

  test('a new home joins the household of the home it is added from', () async {
    answer = (_, _) => 'new';
    final id = await repo().addHome(
      name: 'Lisbon',
      currency: 'EUR',
      from: 'oak',
    );
    expect(id, 'new');
    expect(calls.single.$1, 'create_household');
    expect(calls.single.$2, {
      'p_name': 'Lisbon',
      'p_currency': 'EUR',
      'p_share_from': 'oak',
    });
  });

  test('starting a household is one call, answering the new home', () async {
    answer = (_, _) => 'fresh';
    final id = await repo().startHousehold(name: 'Flat', currency: 'GBP');

    expect(id, 'fresh');
    expect(calls.single.$1, 'start_new_household');
    expect(calls.single.$2, {'p_name': 'Flat', 'p_currency': 'GBP'});
  });

  test('joining another household is one call, answering the home', () async {
    answer = (_, _) => 'theirs';
    expect(await repo().joinHousehold('abcd-efgh'), 'theirs');
    expect(calls.single.$1, 'join_other_household');
    expect(calls.single.$2, {'p_code': 'abcd-efgh'});
  });

  test("a code that seats nobody is the server's sentence", () async {
    final refused = RpcHouseholdsRepository(
      (fn, params) async => throw const PostgrestException(
        message: 'That code has run out. Ask for a new one.',
        code: '22023',
      ),
    );
    await expectLater(
      refused.joinHousehold('x'),
      throwsA(
        isA<HouseholdRefused>().having(
          (e) => e.message,
          'message',
          'That code has run out. Ask for a new one.',
        ),
      ),
    );
  });

  test('a code that matches nothing is refused, and names no home', () async {
    answer = (_, _) => null;
    await expectLater(
      repo().joinHousehold('nope'),
      throwsA(
        isA<HouseholdRefused>().having(
          (e) => e.message,
          'message',
          'No household has that code.',
        ),
      ),
    );
    expect(calls.single.$1, 'join_other_household');
  });

  test('an invite reads its code and when it runs out', () async {
    answer = (_, _) => {
      'code': 'ABCDEFGH',
      'expires_at': '2026-12-01T12:00:00+00:00',
    };
    final invite = await repo().makeInvite();
    expect(invite.display, 'ABCD-EFGH');
    expect(invite.expiresAt.toUtc(), DateTime.utc(2026, 12, 1, 12));
  });

  test(
    "the server's sentence is the refusal; other errors stay errors",
    () async {
      final refused = RpcHouseholdsRepository(
        (fn, params) async => throw const PostgrestException(
          message: 'A household needs a name.',
          code: '22023',
        ),
      );
      await expectLater(
        refused.addHome(name: ' ', currency: 'USD', from: 'oak'),
        throwsA(
          isA<HouseholdRefused>().having(
            (e) => e.message,
            'message',
            'A household needs a name.',
          ),
        ),
      );

      final broken = RpcHouseholdsRepository(
        (fn, params) async => throw const PostgrestException(
          message: 'canceling statement due to statement timeout',
          code: '57014',
        ),
      );
      await expectLater(
        broken.moveTo('oak'),
        throwsA(isA<PostgrestException>()),
      );
    },
  );
}
