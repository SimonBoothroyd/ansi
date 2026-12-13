/// What a phone has seen, in SharedPreferences, and the upgrade rule.
library;

import 'package:ansi/core/sync/device_prefs.dart';
import 'package:ansi/features/tour/data/tour_seen_store.dart';
import 'package:ansi/features/tour/domain/release_notes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final store = TourSeenStore();

  test('a fresh phone has seen nothing', () async {
    SharedPreferences.setMockInitialValues({});
    final seen = await store.read();

    expect(seen.welcome, isFalse);
    expect(seen.notes, isEmpty);
  });

  test('having the welcome marks every note seen', () async {
    SharedPreferences.setMockInitialValues({});
    await store.markWelcome();
    final seen = await store.read();

    expect(seen.welcome, isTrue);
    expect(seen.notes, {for (final n in releaseNotes) n.id});
  });

  test('notes add up', () async {
    SharedPreferences.setMockInitialValues({});
    await store.markNotes(['v0.40.0']);
    await store.markNotes(['v0.41.0', 'v0.40.0']);

    expect((await store.read()).notes, {'v0.40.0', 'v0.41.0'});
  });

  test('the tour keys are not swept on sign-out', () {
    expect(DevicePrefs.sweptOnSignOut, isNot(contains(DevicePrefs.tourPrefix)));
    expect(TourSeenStore.welcomeKey, startsWith(DevicePrefs.tourPrefix));
    expect(TourSeenStore.notesKey, startsWith(DevicePrefs.tourPrefix));
  });

  group('settleUpgradedPhone', () {
    test('a cached household and no tour key: the welcome is had, the notes '
        'are not', () async {
      SharedPreferences.setMockInitialValues({
        '${DevicePrefs.householdIdPrefix}u1': 'h1',
      });
      await settleUpgradedPhone(await SharedPreferences.getInstance());
      final seen = await store.read();

      expect(seen.welcome, isTrue);
      expect(seen.notes, isEmpty);
    });

    test('a fresh install is left to have the welcome', () async {
      SharedPreferences.setMockInitialValues({});
      await settleUpgradedPhone(await SharedPreferences.getInstance());

      expect((await store.read()).welcome, isFalse);
    });

    test('a phone that already decided is left alone', () async {
      SharedPreferences.setMockInitialValues({
        '${DevicePrefs.householdIdPrefix}u1': 'h1',
        TourSeenStore.notesKey: <String>['v0.44.0'],
      });
      await settleUpgradedPhone(await SharedPreferences.getInstance());

      expect((await store.read()).welcome, isFalse);
    });
  });
}
