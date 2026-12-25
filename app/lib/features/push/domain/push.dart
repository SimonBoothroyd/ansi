/// Push: a feast's timers, and the server's other news, on this device with
/// Ansi closed. Pure Dart.
///
/// Each signed-in phone or browser registers how it is reached (an FCM token
/// on Android, a Web Push subscription in a browser) against its person, in
/// the home they live in; the server rings every device of the home that has
/// *Ring on this phone* on (`supabase/functions/_shared/push.ts`). The rows
/// sync to the home without the token, so a tablet can say which other
/// devices ring.
library;

import 'package:meta/meta.dart';

/// What a device is, for the words *Also ringing on Ada’s phone*.
enum PushForm { phone, tablet, computer }

/// [PushForm] from what the device can tell: a browser with no touch is a
/// computer; otherwise a short side of 600 or more is a tablet.
PushForm pushFormFor({
  required bool web,
  required bool touch,
  required double shortestSide,
}) {
  if (web && !touch) return PushForm.computer;
  return shortestSide >= 600 ? PushForm.tablet : PushForm.phone;
}

/// How the server reaches this device.
@immutable
sealed class PushAddress {
  const PushAddress();

  /// `push_device.platform`.
  String get platform;

  /// `push_device.token`: the FCM token, or the subscription's endpoint.
  String get token;
}

/// An Android phone, by its FCM registration token.
final class FcmAddress extends PushAddress {
  const FcmAddress(this.token);

  @override
  final String token;

  @override
  String get platform => 'android';

  @override
  bool operator ==(Object other) => other is FcmAddress && other.token == token;

  @override
  int get hashCode => token.hashCode;
}

/// A browser, by its Web Push subscription.
final class WebPushAddress extends PushAddress {
  const WebPushAddress({
    required this.endpoint,
    required this.p256dh,
    required this.auth,
  });

  final String endpoint;
  final String p256dh;
  final String auth;

  @override
  String get platform => 'web';

  @override
  String get token => endpoint;

  /// `push_device.keys`.
  Map<String, String> get keys => {'p256dh': p256dh, 'auth': auth};

  @override
  bool operator ==(Object other) =>
      other is WebPushAddress &&
      other.endpoint == endpoint &&
      other.p256dh == p256dh &&
      other.auth == auth;

  @override
  int get hashCode => Object.hash(endpoint, p256dh, auth);
}

/// One device of the home, as it syncs.
@immutable
class PushDeviceRow {
  const PushDeviceRow({
    required this.id,
    required this.memberId,
    required this.form,
    required this.rings,
    this.memberName,
  });

  final String id;
  final String memberId;

  /// Its person's name, when their member row has synced.
  final String? memberName;
  final PushForm form;

  /// *Ring on this phone*.
  final bool rings;
}

/// The other devices that ring, as *Also ringing on* finishes it: *Ada’s and
/// Jun’s phones*, *Ada’s tablet*, *Jun’s phone and Ada’s tablet*. Phones
/// first, then tablets, then computers; names in the order given. Null when
/// none rings.
String? alsoRingingOn(Iterable<PushDeviceRow> others) {
  final byForm = <PushForm, List<String>>{};
  final counts = <PushForm, int>{};
  for (final d in others) {
    final name = d.memberName?.trim();
    if (!d.rings || name == null || name.isEmpty) continue;
    counts[d.form] = (counts[d.form] ?? 0) + 1;
    final names = byForm.putIfAbsent(d.form, () => []);
    if (!names.contains(name)) names.add(name);
  }
  final groups = <String>[];
  for (final form in PushForm.values) {
    final names = byForm[form];
    if (names == null) continue;
    final noun = (counts[form] ?? 0) > 1 ? '${form.name}s' : form.name;
    groups.add('${andList([for (final n in names) '$n’s'])} $noun');
  }
  return groups.isEmpty ? null : andList(groups);
}

/// *a*, *a and b*, *a, b and c*.
String andList(List<String> items) => switch (items.length) {
  0 => '',
  1 => items.single,
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};

/// What the cook did to a pushed notification.
enum PushActionKind { open, stop, addMinute, start }

/// A tap or a button on a pushed notification, with the push's own data.
@immutable
class PushTap {
  const PushTap(this.kind, this.data);

  final PushActionKind kind;

  /// The push's flat strings (`kind`, `title`, `body`, `tag`, and its own).
  final Map<String, String> data;

  /// A feast timer's push (`feast_timer`).
  bool get isFeastTimer => data['kind'] == 'feast_timer';

  /// A push for something due to go in (`feast_start`).
  bool get isFeastStart => data['kind'] == 'feast_start';

  String? get feastId => data['feast_id'];
  String? get taskId => data['task_id'];

  /// Where a tap opens the app, an app path.
  String? get route => data['route'];
}

/// Reads a tap as the device hands it over: `{action, data}`. Null for
/// anything else.
PushTap? pushTapFrom(Object? raw) {
  if (raw is! Map) return null;
  final kind = switch (raw['action']) {
    'open' => PushActionKind.open,
    'stop' => PushActionKind.stop,
    'add_minute' => PushActionKind.addMinute,
    'start' => PushActionKind.start,
    _ => null,
  };
  final data = raw['data'];
  if (kind == null || data is! Map) return null;
  return PushTap(kind, {
    for (final MapEntry(:key, :value) in data.entries)
      if (key is String && value is String) key: value,
  });
}
