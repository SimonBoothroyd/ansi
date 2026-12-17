/// [PushPlatform] in a browser: Web Push through Ansi's own worker
/// (`web/push/sw.js`), subscribed with the server's VAPID public key.
///
/// The worker is registered with its own folder as scope, so it controls no
/// page and Flutter's loader leaves it alone (see the worker's header). A tap
/// on its notification reaches the app as a message to an open tab, or as
/// `?push_action=…&push_data=…` on a tab it opens.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../domain/push.dart';
import '../domain/push_ports.dart';

@JS('Intl.DateTimeFormat')
extension type _DateTimeFormat._(JSObject _) implements JSObject {
  external factory _DateTimeFormat();
  external _ResolvedOptions resolvedOptions();
}

extension type _ResolvedOptions._(JSObject _) implements JSObject {
  external String? get timeZone;
}

class WebPushPlatform implements PushPlatform {
  WebPushPlatform({required String vapidPublicKey})
    : _vapidPublicKey = vapidPublicKey;

  final String _vapidPublicKey;

  String get _scope =>
      Uri.parse(web.document.baseURI).resolve('push/').toString();

  web.ServiceWorkerContainer get _workers => web.window.navigator.serviceWorker;

  @override
  bool get available {
    if (_vapidPublicKey.isEmpty) return false;
    try {
      return web.window.isSecureContext &&
          globalContext.has('PushManager') &&
          web.window.navigator.has('serviceWorker');
      // Any browser that throws on the probe has no push.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return false;
    }
  }

  @override
  bool get touch => web.window.navigator.maxTouchPoints > 0;

  @override
  Future<void> init({
    required void Function(PushTap tap) onTap,
    required void Function() onNewAddress,
  }) async {
    if (!available) return;
    _workers.addEventListener(
      'message',
      (web.MessageEvent event) {
        final message = event.data.dartify();
        if (message is! Map) return;
        if (pushTapFrom(message['ansiPush']) case final tap?) onTap(tap);
      }.toJS,
    );
    _workers.startMessages();
    if (_launchTap() case final tap?) onTap(tap);
  }

  /// The tap a worker opened this tab for, read once and cleared from the
  /// address so a reload does not act on it again.
  PushTap? _launchTap() {
    final uri = Uri.base;
    final action = uri.queryParameters['push_action'];
    final raw = uri.queryParameters['push_data'];
    if (action == null) return null;
    final clean = uri.replace(
      queryParameters: {
        for (final e in uri.queryParameters.entries)
          if (e.key != 'push_action' && e.key != 'push_data') e.key: e.value,
      },
    );
    final url = clean.toString().replaceFirst(RegExp(r'\?(?=#|$)'), '');
    web.window.history.replaceState(null, '', url);
    try {
      return pushTapFrom({'action': action, 'data': jsonDecode(raw ?? '{}')});
    } on FormatException {
      return null;
    }
  }

  @override
  Future<PushAddress?> address({required bool ask}) async {
    if (!available) return null;
    try {
      if (web.Notification.permission != 'granted') {
        if (!ask || web.Notification.permission == 'denied') return null;
        final answer = await web.Notification.requestPermission().toDart;
        if (answer.toDart != 'granted') return null;
      }
      final registration = await _workers
          .register(
            '${_scope}sw.js'.toJS,
            web.RegistrationOptions(scope: _scope),
          )
          .toDart;
      await _activated(registration);
      final key = _fromBase64Url(_vapidPublicKey);
      final manager = registration.pushManager;
      var subscription = await manager.getSubscription().toDart;
      if (subscription != null && !_sameKey(subscription, key)) {
        // The server's key changed: the old subscription is dead to it.
        await subscription.unsubscribe().toDart;
        subscription = null;
      }
      subscription ??= await manager
          .subscribe(
            web.PushSubscriptionOptionsInit(
              userVisibleOnly: true,
              applicationServerKey: key.toJS,
            ),
          )
          .toDart;
      final p256dh = subscription.getKey('p256dh');
      final auth = subscription.getKey('auth');
      if (p256dh == null || auth == null) return null;
      return WebPushAddress(
        endpoint: subscription.endpoint,
        p256dh: _toBase64Url(p256dh.toDart.asUint8List()),
        auth: _toBase64Url(auth.toDart.asUint8List()),
      );
      // A browser refusing push (private mode, no push service) is no error.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> timeZone() async {
    try {
      return _DateTimeFormat().resolvedOptions().timeZone;
      // A browser without Intl's zones: the kitchen's clock falls to UTC.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return null;
    }
  }

  @override
  bool get opensNotificationSettings => false;

  @override
  Future<bool?> notificationsAllowed() async {
    if (!available) return null;
    try {
      return switch (web.Notification.permission) {
        'granted' => true,
        'denied' => false,
        _ => null,
      };
      // A browser without notifications at all: not known.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return null;
    }
  }

  /// A browser's site settings cannot be opened from a page.
  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> forget() async {
    if (!available) return;
    try {
      final registration = await _workers.getRegistration(_scope).toDart;
      final subscription = await registration?.pushManager
          .getSubscription()
          .toDart;
      await subscription?.unsubscribe().toDart;
      // Nothing subscribed, or no push here: nothing to drop.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {}
  }

  /// Waits, briefly, for a just-registered worker to be active: a push
  /// subscription needs one.
  Future<void> _activated(web.ServiceWorkerRegistration registration) async {
    for (var i = 0; i < 50 && registration.active == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  bool _sameKey(web.PushSubscription subscription, Uint8List key) {
    final there = subscription.options.applicationServerKey;
    if (there == null) return true;
    final bytes = there.toDart.asUint8List();
    if (bytes.length != key.length) return false;
    for (var i = 0; i < key.length; i++) {
      if (bytes[i] != key[i]) return false;
    }
    return true;
  }
}

Uint8List _fromBase64Url(String value) =>
    base64Url.decode(value.padRight((value.length + 3) ~/ 4 * 4, '='));

String _toBase64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
