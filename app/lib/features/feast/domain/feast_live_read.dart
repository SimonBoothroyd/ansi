/// When a screen that reads a feast's planning from the server reads again,
/// and what its connection strip says. Pure Dart, so every second of it is
/// testable.
///
/// A read happens on open; whenever the doorbell's channel joins, first or
/// again (Realtime does not replay what a dropped socket missed); on each
/// ring; on resume; and when the network returns. A safety read every 20 s
/// covers a socket that died without saying so, while the run is going or
/// the channel is down. After a failed read it tries again at 2, 4 and 8 s,
/// then every 15 s.
///
/// The strip shows only after 3 s without a connection, so an ordinary
/// rejoin never flickers it, and goes the moment the channel and a read are
/// both back: grey, *Reconnecting to Ansi · updated 01:44*, while only the
/// live updates are down and the last read is under 30 s old (taps still
/// send); amber, *Offline · as of 01:44 · trying again*, once a read has
/// failed (the screen greys and nothing sends).
library;

import 'package:meta/meta.dart';

/// How long without a connection before the strip shows.
const feastStripGrace = Duration(seconds: 3);

/// How old a read may be and still stand while the channel is down.
const feastFreshRead = Duration(seconds: 30);

/// The safety read's interval.
const feastSafetyRead = Duration(seconds: 20);

/// The wait before the next read after [failures] failed in a row: 2, 4 and
/// 8 s, then every 15 s.
Duration feastRetryAfter(int failures) => switch (failures) {
  <= 1 => const Duration(seconds: 2),
  2 => const Duration(seconds: 4),
  3 => const Duration(seconds: 8),
  _ => const Duration(seconds: 15),
};

/// The doorbell's channel.
enum FeastChannel {
  /// Not joined yet.
  joining,

  /// Joined: changes arrive live.
  subscribed,

  /// Dropped; the client rejoins by itself.
  lost,
}

/// What the strip under the header says.
@immutable
sealed class FeastStrip {
  const FeastStrip();
}

/// Nothing: connected, or not long enough without to say so.
final class FeastStripNone extends FeastStrip {
  const FeastStripNone();
}

/// Grey: the live updates are down, the last read is fresh. Taps send.
final class FeastStripReconnecting extends FeastStrip {
  const FeastStripReconnecting(this.updatedAt);

  /// When the last read worked, on this device's clock.
  final DateTime updatedAt;
}

/// Amber: a read has failed. The screen greys and nothing sends.
final class FeastStripOffline extends FeastStrip {
  const FeastStripOffline(this.asOf);

  /// When the last read worked, on this device's clock.
  final DateTime asOf;
}

/// A screen's link to the server: its channel and its reads, on this
/// device's clock.
@immutable
class FeastLink {
  const FeastLink({
    required this.channel,
    this.lastGoodAt,
    this.lastTriedAt,
    this.failures = 0,
    this.troubleSince,
  });

  /// Opened at [now]: no channel and no read yet.
  factory FeastLink.opening(DateTime now) =>
      FeastLink(channel: FeastChannel.joining, troubleSince: now);

  final FeastChannel channel;

  /// When the last read that worked answered.
  final DateTime? lastGoodAt;

  /// When the last read was tried, whatever came of it.
  final DateTime? lastTriedAt;

  /// Reads failed since the last one that worked.
  final int failures;

  /// Since when the screen has been without its channel or a good read;
  /// null while it has both.
  final DateTime? troubleSince;

  /// No read has answered yet.
  bool get unread => lastGoodAt == null;

  /// The last read failed.
  bool get lastFailed => failures > 0;

  FeastLink _with({
    required DateTime? troubleSince,
    FeastChannel? channel,
    DateTime? lastGoodAt,
    DateTime? lastTriedAt,
    int? failures,
  }) => FeastLink(
    channel: channel ?? this.channel,
    lastGoodAt: lastGoodAt ?? this.lastGoodAt,
    lastTriedAt: lastTriedAt ?? this.lastTriedAt,
    failures: failures ?? this.failures,
    troubleSince: troubleSince,
  );

  /// A read answered at [now].
  FeastLink readOk(DateTime now) => _with(
    lastGoodAt: now,
    lastTriedAt: now,
    failures: 0,
    troubleSince: channel == FeastChannel.subscribed
        ? null
        : troubleSince ?? now,
  );

  /// A read failed at [now].
  FeastLink readFailed(DateTime now) => _with(
    lastTriedAt: now,
    failures: failures + 1,
    troubleSince: troubleSince ?? now,
  );

  /// The channel became [to] at [now].
  FeastLink channelIs(FeastChannel to, DateTime now) => _with(
    channel: to,
    troubleSince:
        to == FeastChannel.subscribed && !lastFailed && lastGoodAt != null
        ? null
        : troubleSince ?? now,
  );

  /// The strip at [now].
  FeastStrip strip(DateTime now) {
    final good = lastGoodAt;
    final since = troubleSince;
    if (good == null || since == null) return const FeastStripNone();
    if (now.difference(since) < feastStripGrace) return const FeastStripNone();
    if (lastFailed || now.difference(good) >= feastFreshRead) {
      return FeastStripOffline(good);
    }
    return FeastStripReconnecting(good);
  }

  /// Whether nothing may be sent at [now]: the amber strip.
  bool frozen(DateTime now) => strip(now) is FeastStripOffline;

  /// When the strip next changes on its own, for a screen to redraw then;
  /// null when it will not without something else happening.
  DateTime? stripChangesAt() {
    final since = troubleSince;
    final good = lastGoodAt;
    if (since == null || good == null) return null;
    final shows = since.add(feastStripGrace);
    final stale = good.add(feastFreshRead);
    return shows.isBefore(stale) ? shows : stale;
  }

  /// When to read next, while the run [going] is planned or waits on a
  /// cook; null for no read until something rings.
  DateTime? nextReadAt({required DateTime now, required bool going}) {
    final tried = lastTriedAt;
    if (tried == null) return now;
    if (lastFailed) return tried.add(feastRetryAfter(failures));
    if (going || channel != FeastChannel.subscribed) {
      return tried.add(feastSafetyRead);
    }
    return null;
  }
}
