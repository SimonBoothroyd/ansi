/// `PushPlatform` on Android: Firebase, through the `io.ansi.app/push`
/// channel (`PushBridge.kt`). A build without `google-services.json` has no
/// Firebase, so `address` answers null and nothing registers.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/push.dart';
import '../domain/push_ports.dart';

class AndroidPushPlatform implements PushPlatform {
  AndroidPushPlatform({MethodChannel? channel, bool? android})
    : _channel = channel ?? const MethodChannel('io.ansi.app/push'),
      _android =
          android ??
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final MethodChannel _channel;
  final bool _android;

  @override
  bool get available => _android;

  @override
  bool get touch => true;

  @override
  Future<void> init({
    required void Function(PushTap tap) onTap,
    required void Function() onNewAddress,
  }) async {
    if (!_android) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'action':
          if (pushTapFrom(call.arguments) case final tap?) onTap(tap);
        case 'token':
          onNewAddress();
      }
    });
    if (pushTapFrom(await _call<Object?>('takeLaunch')) case final tap?) {
      onTap(tap);
    }
  }

  @override
  Future<PushAddress?> address({required bool ask}) async {
    if (!_android) return null;
    final token = await _call<String>('token');
    return token == null || token.isEmpty ? null : FcmAddress(token);
  }

  @override
  Future<String?> timeZone() async =>
      _android ? _call<String>('timeZone') : null;

  @override
  bool get opensNotificationSettings => _android;

  @override
  Future<bool?> notificationsAllowed() async =>
      _android ? _call<bool>('notificationsAllowed') : null;

  @override
  Future<void> openNotificationSettings() async {
    if (_android) await _call<void>('openNotificationSettings');
  }

  @override
  Future<void> forget() async {
    if (_android) await _call<void>('forget');
  }

  /// A call that answers null on any failure: push is never worth a crash.
  Future<T?> _call<T>(String method) async {
    try {
      return await _channel.invokeMethod<T>(method);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
