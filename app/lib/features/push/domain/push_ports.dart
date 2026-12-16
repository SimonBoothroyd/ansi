/// What push asks of the device and of the database. Pure Dart; the
/// implementations are in `data/`, and tests fake both.
library;

import 'push.dart';

/// The device's side of push: Firebase on Android (`PushBridge.kt`), the
/// service worker in a browser (`web/push/sw.js`).
abstract interface class PushPlatform {
  /// Whether this build can be reached at all: Android, or a browser with
  /// push and a VAPID key built in. Firebase may still turn out unset.
  bool get available;

  /// Whether the screen takes touch: a browser without it is a computer.
  bool get touch;

  /// Starts listening for taps on pushed notifications, the one that
  /// launched the app included, and for a new address.
  Future<void> init({
    required void Function(PushTap tap) onTap,
    required void Function() onNewAddress,
  });

  /// How the server reaches this device, or null when it cannot: no
  /// Firebase in the build, no permission yet in a browser. A browser asks
  /// for permission only when [ask] (a tap on *Ring on this phone*).
  Future<PushAddress?> address({required bool ask});

  /// The device's IANA time zone, the kitchen's clock.
  Future<String?> timeZone();

  /// Drops this device's address at the push service, so nothing sent to it
  /// arrives: signing out.
  Future<void> forget();
}

/// This device's id in `push_device`: made once per sign-in, swept on
/// sign-out (and read by the Android service, which shows nothing without
/// it).
abstract interface class PushDeviceIdStore {
  Future<String?> read();

  Future<String> readOrCreate();
}
