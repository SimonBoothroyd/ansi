/// [HouseholdsRepository] over the server's household functions (0062).
///
/// Nothing here touches the local database: the list, the codes and the
/// choices are server facts, and what a choice changes reaches the phone by
/// the session's re-sync.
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
  Future<List<HouseholdChoice>> households() async {
    final rows = await _call('my_households');
    return [
      for (final row
          in (rows as List? ?? const []).cast<Map<String, Object?>>())
        HouseholdChoice(
          id: row['household_id']! as String,
          name: row['name']! as String,
          currency: row['currency'] as String? ?? 'USD',
          owns: row['owns'] == true,
          current: row['active'] == true,
          memberNames: [
            for (final n in (row['member_names'] as List? ?? const [])) '$n',
          ],
        ),
    ];
  }

  @override
  Future<String> createHousehold({
    required String name,
    required String currency,
    String? shareFrom,
  }) async {
    final id = await _call('create_household', {
      'p_name': name,
      'p_currency': currency,
      'p_share_from': shareFrom,
    });
    return '$id';
  }

  @override
  Future<String> joinWithCode(String code) async {
    final answer = await _call('join_household', {'p_code': code});
    final map = answer is Map ? answer : const <String, Object?>{};
    final id = map['household_id'];
    if (id is String) return id;
    final refusal = JoinRefusal.fromWire(map['error'] as String?);
    throw HouseholdRefused(
      refusal?.message ?? 'That code couldn’t be used. Ask for a new one.',
    );
  }

  @override
  Future<String> chooseHousehold(String householdId) async =>
      '${await _call('switch_household', {'p_household_id': householdId})}';

  @override
  Future<HouseholdInvite> makeInvite() async {
    final answer = await _call('create_household_invite');
    final map = answer! as Map;
    return HouseholdInvite(
      code: map['code']! as String,
      expiresAt: DateTime.parse(map['expires_at']! as String).toLocal(),
    );
  }

  @override
  Future<String> leaveHousehold(String householdId) async =>
      '${await _call('leave_household', {'p_household_id': householdId})}';
}
