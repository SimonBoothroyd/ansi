/// [PushDeviceIdStore] over [SharedPreferences], under
/// [DevicePrefs.pushPrefix], swept on sign-out.
library;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/sync/device_prefs.dart';
import '../domain/push_ports.dart';

class PrefsPushDeviceIdStore implements PushDeviceIdStore {
  const PrefsPushDeviceIdStore();

  /// `AnsiPushService.kt` reads this key (as `flutter.ansi.push.device`).
  static const _key = '${DevicePrefs.pushPrefix}device';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<String> readOrCreate() async {
    final prefs = await SharedPreferences.getInstance();
    final there = prefs.getString(_key);
    if (there != null) return there;
    final id = const Uuid().v4();
    await prefs.setString(_key, id);
    return id;
  }
}
