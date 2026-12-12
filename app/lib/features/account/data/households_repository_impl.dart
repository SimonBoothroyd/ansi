/// [HouseholdsRepository] over the server's household functions.
///
/// Nothing here touches the local database: the household, the codes and the
/// moves are server facts, and what a move changes reaches the phone by the
/// session's re-sync.
///
/// The server keeps a member row per home, so taking a person out of their
/// household is a `leave_household` for each of its homes, after the new
/// household has them. Each leave is best-effort: the person already has
/// somewhere to live, and a home they have no row in refuses, which is the
/// answer wanted.
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/households_repository.dart';

/// Calls one Postgres function over PostgREST. A function rather than a
/// client, so a test can fake the network boundary.
typedef HouseholdRpc =
    Future<Object?> Function(String fn, Map<String, Object?> params);

/// The SQLSTATEs the household functions raise for a refusal the person can
/// act on (their messages are written for the person). Anything else is a
/// failure, not a refusal.
const _refusalCodes = {'22023', '23505', '23514', '42501'};

class RpcHouseholdsRepository implements HouseholdsRepository {
  const RpcHouseholdsRepository(this._rpc);

  final HouseholdRpc _rpc;

  Future<Object?> _call(
    String fn, [
    Map<String, Object?> params = const {},
  ]) async {
    try {
      return await _rpc(fn, params);
    } on PostgrestException catch (e) {
      if (_refusalCodes.contains(e.code)) throw HouseholdRefused(e.message);
      rethrow;
    }
  }

  @override
  Future<Household> household() async {
    final answer = await _call('my_household');
    final map = answer is Map ? answer : const <String, Object?>{};
    return Household(
      homes: [
        for (final home in _maps(map['homes']))
          Home(
            id: home['id']! as String,
            name: home['name'] as String? ?? '',
            currency: home['currency'] as String? ?? 'USD',
            weekStartsOn: (home['week_starts_on'] as num?)?.toInt() ?? 1,
            members: [
              for (final m in _maps(home['members']))
                HomeMember(
                  id: m['id']! as String,
                  name: m['name'] as String? ?? '',
                  here: m['here'] as bool?,
                ),
            ],
          ),
      ],
    );
  }

  static Iterable<Map<String, Object?>> _maps(Object? list) =>
      (list as List? ?? const []).whereType<Map<Object?, Object?>>().map(
        Map<String, Object?>.from,
      );

  @override
  Future<String> moveTo(String homeId) async =>
      '${await _call('switch_household', {'p_household_id': homeId})}';

  @override
  Future<String> addHome({
    required String name,
    required String currency,
    required String from,
  }) async {
    final id = await _call('create_household', {
      'p_name': name,
      'p_currency': currency,
      'p_share_from': from,
    });
    return '$id';
  }

  @override
  Future<String> startHousehold({
    required String name,
    required String currency,
  }) async {
    final before = await household();
    final made = await _call('create_household', {
      'p_name': name,
      'p_currency': currency,
      'p_share_from': null,
    });
    final id = '$made';
    await _leave(before, keeping: id);
    return id;
  }

  @override
  Future<String> joinHousehold(String code) async {
    final before = await household();
    final answer = await _call('join_household', {'p_code': code});
    final map = answer is Map ? answer : const <String, Object?>{};
    final id = map['household_id'];
    if (id is! String) {
      final refusal = JoinRefusal.fromWire(map['error'] as String?);
      throw HouseholdRefused(
        refusal?.message ?? 'That code couldn’t be used. Ask for a new one.',
      );
    }
    // A code for one of this household's own homes is a move, not a leaving.
    if (before.homes.every((h) => h.id != id)) {
      await _leave(before, keeping: id);
    }
    return id;
  }

  /// Leaves every home of [before], never [keeping]. A home the person has
  /// no row in refuses, and that is the answer wanted; a home that cannot be
  /// reached is left as it is, because the person already lives elsewhere.
  Future<void> _leave(Household before, {required String keeping}) async {
    for (final home in before.homes) {
      if (home.id == keeping) continue;
      try {
        await _call('leave_household', {'p_household_id': home.id});
      } on Exception {
        continue;
      }
    }
  }

  @override
  Future<HouseholdInvite> makeInvite() async {
    final answer = await _call('create_household_invite');
    final map = answer! as Map;
    return HouseholdInvite(
      code: map['code']! as String,
      expiresAt: DateTime.parse(map['expires_at']! as String).toLocal(),
    );
  }
}
