/// [RpcHouseholdsRepository]: what each household function's answer becomes,
/// and which server errors are refusals the person can act on.
library;

import 'package:ansi/features/account/data/households_repository_impl.dart';
import 'package:ansi/features/account/domain/households_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<(String, Map<String, Object?>)> calls;
  late Object? Function(String fn) answer;

  RpcHouseholdsRepository repo() => RpcHouseholdsRepository((fn, params) async {
    calls.add((fn, params));
    return answer(fn);
  });

  setUp(() {
    calls = [];
    answer = (_) => null;
  });

  test('the list reads every household, its people and whether it is '
      "the phone's", () async {
    answer = (_) => [
      {
        'household_id': 'h1',
        'name': 'Home',
        'currency': 'USD',
        'owns': false,
        'active': true,
        'member_names': ['Simon', 'Wren'],
      },
      {
        'household_id': 'h2',
        'name': 'Abroad',
        'currency': 'EUR',
        'owns': true,
        'active': false,
        'member_names': ['Wren'],
      },
    ];
    final list = await repo().households();

    expect(calls.single.$1, 'my_households');
    expect(list.map((h) => h.name), ['Home', 'Abroad']);
    expect(list.first.current, isTrue);
    expect(list.first.hasRoom, isFalse);
    expect(list.last.owns, isTrue);
    expect(list.last.currency, 'EUR');
  });

  test('create sends the name, the currency and what to copy', () async {
    answer = (_) => 'h-new';
    final id = await repo().createHousehold(
      name: 'Abroad',
      currency: 'EUR',
      shareFrom: 'h1',
    );
    expect(id, 'h-new');
    expect(calls.single.$1, 'create_household');
    expect(calls.single.$2, {
      'p_name': 'Abroad',
      'p_currency': 'EUR',
      'p_share_from': 'h1',
    });
  });

  test('a code that seats somebody answers the household', () async {
    answer = (_) => {'household_id': 'h1'};
    expect(await repo().joinWithCode('abcd-efgh'), 'h1');
    expect(calls.single.$1, 'join_household');
    expect(calls.single.$2, {'p_code': 'abcd-efgh'});
  });

  test('a code that seats nobody is a refusal with its reason', () async {
    for (final (wire, refusal) in [
      ('unknown', JoinRefusal.unknown),
      ('expired', JoinRefusal.expired),
      ('used', JoinRefusal.used),
      ('full', JoinRefusal.full),
      ('slow_down', JoinRefusal.slowDown),
    ]) {
      answer = (_) => {'error': wire};
      await expectLater(
        repo().joinWithCode('x'),
        throwsA(
          isA<HouseholdRefused>().having(
            (e) => e.message,
            'message',
            refusal.message,
          ),
        ),
      );
    }
  });

  test('an invite reads its code and when it runs out', () async {
    answer = (_) => {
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
          message: 'You already have a household of your own.',
          code: '23505',
        ),
      );
      await expectLater(
        refused.createHousehold(name: 'x', currency: 'USD'),
        throwsA(
          isA<HouseholdRefused>().having(
            (e) => e.message,
            'message',
            'You already have a household of your own.',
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
        broken.chooseHousehold('h1'),
        throwsA(isA<PostgrestException>()),
      );
    },
  );
}
