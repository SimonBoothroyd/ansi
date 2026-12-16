/// The home's `push_device` rows. Pure Dart; the implementation is
/// `data/push_device_repository_impl.dart`.
library;

import 'push.dart';

/// The `push_device` rows: registered through the server, read as synced.
abstract interface class PushDeviceRepository {
  /// Makes or refreshes this device's row (`push_device_register`): online.
  Future<void> register({
    required String id,
    required PushAddress address,
    required PushForm form,
    String? timeZone,
  });

  /// Signing out: this device rings for this person no more
  /// (`push_device_forget`): online.
  Future<void> forgetDevice(String id);

  /// The home's live devices of the people who live here, with their names.
  Stream<List<PushDeviceRow>> watchDevices();

  /// *Ring on this phone*, on this device's own row.
  Future<void> setRings(String id, {required bool on});
}
