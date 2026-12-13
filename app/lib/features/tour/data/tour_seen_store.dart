/// What this phone has seen of the tours, in [SharedPreferences] under
/// [DevicePrefs.tourPrefix], which sign-out does not sweep.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/sync/device_prefs.dart';
import '../domain/release_notes.dart';
import '../domain/tour.dart';

part 'tour_seen_store.g.dart';

/// [TourSeen] read from and written to [SharedPreferences].
class TourSeenStore {
  /// `true` once the welcome tour has been had on this phone.
  static const welcomeKey = '${DevicePrefs.tourPrefix}welcome';

  /// The ids of the release notes this phone has shown.
  static const notesKey = '${DevicePrefs.tourPrefix}notes';

  Future<TourSeen> read() async {
    final prefs = await SharedPreferences.getInstance();
    return TourSeen(
      welcome: prefs.getBool(welcomeKey) ?? false,
      notes: {...?prefs.getStringList(notesKey)},
    );
  }

  /// Records the welcome tour as had, and every note as seen: a phone that
  /// has just had the welcome has no news to catch up on.
  Future<void> markWelcome() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(welcomeKey, true);
    await _addNotes(prefs, [for (final n in releaseNotes) n.id]);
  }

  /// Records [ids] as shown.
  Future<void> markNotes(Iterable<String> ids) async =>
      _addNotes(await SharedPreferences.getInstance(), ids);

  Future<void> _addNotes(SharedPreferences prefs, Iterable<String> ids) =>
      prefs.setStringList(notesKey, [
        ...{...?prefs.getStringList(notesKey), ...ids},
      ]);
}

/// Counts the welcome tour as had on a phone that already had the app.
///
/// Run once at launch, before the session can cache a household: a cached
/// household with no tour key at all is a phone that signed in before tours
/// existed, so it gets the release notes and never the welcome. A fresh
/// install has neither, and a phone that has already decided has a tour key.
Future<void> settleUpgradedPhone(SharedPreferences prefs) async {
  final keys = prefs.getKeys();
  if (keys.any((k) => k.startsWith(DevicePrefs.tourPrefix))) return;
  if (!keys.any((k) => k.startsWith(DevicePrefs.householdIdPrefix))) return;
  await prefs.setBool(TourSeenStore.welcomeKey, true);
}

@Riverpod(keepAlive: true)
TourSeenStore tourSeenStore(Ref ref) => TourSeenStore();
