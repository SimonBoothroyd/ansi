/// [HouseholdsRepository] over the server's household functions.
///
/// Nothing here touches the local database: the household, the codes and the
/// moves are server facts, and what a move changes reaches the phone by the
/// session's re-sync. Start and Join are one server call each: the new
/// household and the leaving of the old one land together or not at all.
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
                  me: m['me'] == true,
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
    final id = await _call('start_new_household', {
      'p_name': name,
      'p_currency': currency,
    });
    return '$id';
  }

  @override
  Future<String> joinHousehold(String code) async {
    final id = await _call('join_other_household', {'p_code': code});
    // A code that matches nothing answers null; the server counts the miss.
    if (id == null) throw const HouseholdRefused('No household has that code.');
    return '$id';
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
