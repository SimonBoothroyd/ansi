/// [PushDeviceRepository]: registering and leaving through the server's two
/// RPCs (migration 0070), the home's devices read from the synced
/// `push_device` table, and *Ring on this phone* written there.
library;

import 'package:sqlite_async/sqlite_async.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/push.dart';
import '../domain/push_device_repository.dart';

class SupabasePushDeviceRepository implements PushDeviceRepository {
  SupabasePushDeviceRepository(
    this._db,
    this._supabase, {
    required String householdId,
    DateTime Function()? now,
  }) : _householdId = householdId,
       _now = now ?? DateTime.now;

  final SqliteConnection _db;
  final SupabaseClient _supabase;
  final String _householdId;
  final DateTime Function() _now;

  @override
  Future<void> register({
    required String id,
    required PushAddress address,
    required PushForm form,
    String? timeZone,
  }) => _supabase.rpc<void>(
    'push_device_register',
    params: {
      'p_id': id,
      'p_platform': address.platform,
      'p_form': form.name,
      'p_token': address.token,
      'p_keys': switch (address) {
        final WebPushAddress web => web.keys,
        FcmAddress() => null,
      },
      'p_time_zone': timeZone,
    },
  );

  @override
  Future<void> forgetDevice(String id) =>
      _supabase.rpc<void>('push_device_forget', params: {'p_id': id});

  @override
  Stream<List<PushDeviceRow>> watchDevices() => _db
      .watch(
        // A column from each joined table, so the watch hears both.
        'SELECT d.id, d.member_id, d.form, d.rings, m.display_name, '
        'm.here, m.deleted_at AS member_deleted_at '
        'FROM push_device d '
        'LEFT JOIN household_member m ON m.id = d.member_id '
        'WHERE d.household_id = ? AND d.deleted_at IS NULL '
        'ORDER BY m.sort_order, m.display_name, d.id',
        parameters: [_householdId],
      )
      .map(
        (rows) => [
          for (final r in rows)
            // The server rings only those who live here (`push_devices_of`).
            if (r['member_deleted_at'] == null && r['here'] != 0)
              PushDeviceRow(
                id: r['id'] as String,
                memberId: r['member_id'] as String,
                memberName: r['display_name'] as String?,
                form: PushForm.values.firstWhere(
                  (f) => f.name == r['form'],
                  orElse: () => PushForm.phone,
                ),
                rings: (r['rings'] as int? ?? 1) != 0,
              ),
        ],
      );

  @override
  Future<void> setRings(String id, {required bool on}) => _db.execute(
    'UPDATE push_device SET rings = ?, updated_at = ? WHERE id = ?',
    [if (on) 1 else 0, _now().toUtc().toIso8601String(), id],
  );
}
