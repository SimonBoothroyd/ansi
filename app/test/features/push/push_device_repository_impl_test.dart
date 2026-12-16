// The home's devices on this device: registered and forgotten through the
// server's two RPCs, read from the synced table with their people's names
// (never a device of someone who lives elsewhere now), and *Ring on this
// phone* written on this device's own row.
import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/push/data/push_device_repository_impl.dart';
import 'package:ansi/features/push/domain/push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/test_db.dart';

const _home = 'home-1';

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  final calls = <(String, Map<String, Object?>)>[];

  SupabasePushDeviceRepository repo() => SupabasePushDeviceRepository(
    db,
    SupabaseClient(
      'https://example.test',
      'anon',
      httpClient: MockClient((request) async {
        calls.add((
          request.url.path.split('/').last,
          jsonDecode(request.body) as Map<String, Object?>,
        ));
        return http.Response('', 204, request: request);
      }),
    ),
    householdId: _home,
    now: () => DateTime.utc(2026, 12, 25, 13),
  );

  setUp(() async {
    (db, dir) = await openTestDb();
    calls.clear();
    for (final (id, name, here) in [
      ('ada', 'Ada', 1),
      ('jun', 'Jun', null),
      ('bo', 'Bo', 0),
    ]) {
      await db.execute(
        'INSERT INTO household_member (id, household_id, display_name, '
        'sort_order, here) VALUES (?, ?, ?, ?, ?)',
        [id, _home, name, id.length, here],
      );
    }
    for (final (id, member, form, rings, home, deleted) in [
      ('d-ada', 'ada', 'phone', 1, _home, null),
      ('d-jun', 'jun', 'tablet', 0, _home, null),
      ('d-bo', 'bo', 'phone', 1, _home, null),
      ('d-old', 'ada', 'phone', 1, _home, '2026-12-01T00:00:00Z'),
      ('d-else', 'ada', 'phone', 1, 'home-2', null),
    ]) {
      await db.execute(
        'INSERT INTO push_device (id, household_id, member_id, platform, '
        'form, rings, deleted_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [id, home, member, 'android', form, rings, deleted],
      );
    }
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test('the home’s live devices, named, of the people who live here', () async {
    final devices = await repo().watchDevices().first;
    expect([for (final d in devices) d.id], ['d-ada', 'd-jun']);
    expect(devices.first.memberName, 'Ada');
    expect(devices.first.rings, isTrue);
    expect(devices.last.form, PushForm.tablet);
    expect(devices.last.rings, isFalse);
  });

  test('Ring on this phone writes the row’s own flag', () async {
    final r = repo();
    await r.setRings('d-ada', on: false);
    final ada = (await r.watchDevices().first).firstWhere(
      (d) => d.id == 'd-ada',
    );
    expect(ada.rings, isFalse);
    final row = await db.get(
      'SELECT rings, updated_at FROM push_device WHERE id = ?',
      ['d-ada'],
    );
    expect(row['rings'], 0);
    expect(row['updated_at'], '2026-12-25T13:00:00.000Z');
  });

  test('a phone registers by its token, with no keys', () async {
    await repo().register(
      id: 'd-ada',
      address: const FcmAddress('tok'),
      form: PushForm.phone,
      timeZone: 'Europe/London',
    );
    expect(calls.single.$1, 'push_device_register');
    expect(calls.single.$2, {
      'p_id': 'd-ada',
      'p_platform': 'android',
      'p_form': 'phone',
      'p_token': 'tok',
      'p_keys': null,
      'p_time_zone': 'Europe/London',
    });
  });

  test(
    'a browser registers its endpoint and keys; forgetting names the id',
    () async {
      final r = repo();
      await r.register(
        id: 'd-web',
        address: const WebPushAddress(
          endpoint: 'https://push.example/abc',
          p256dh: 'p',
          auth: 'a',
        ),
        form: PushForm.tablet,
      );
      await r.forgetDevice('d-web');
      expect(calls.first.$2['p_keys'], {'p256dh': 'p', 'auth': 'a'});
      expect(calls.first.$2['p_platform'], 'web');
      expect(calls.last.$1, 'push_device_forget');
      expect(calls.last.$2, {'p_id': 'd-web'});
    },
  );
}
