/// The browser's push, which only exists on the web. This is the stub every
/// other platform compiles; `web_push_platform_web.dart` is the real one,
/// chosen by the conditional import in `push_providers.dart`.
library;

import '../domain/push.dart';
import '../domain/push_ports.dart';

/// Never reached: off the web the Android platform answers.
class WebPushPlatform implements PushPlatform {
  // The same constructor as the web's, which reads the key.
  // ignore: avoid_unused_constructor_parameters
  WebPushPlatform({required String vapidPublicKey});

  @override
  bool get available => false;

  @override
  bool get touch => false;

  @override
  Future<void> init({
    required void Function(PushTap tap) onTap,
    required void Function() onNewAddress,
  }) async {}

  @override
  Future<PushAddress?> address({required bool ask}) async => null;

  @override
  Future<String?> timeZone() async => null;

  @override
  bool get opensNotificationSettings => false;

  @override
  Future<bool?> notificationsAllowed() async => null;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> forget() async {}
}
