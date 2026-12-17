/// When a screen reading a feast's planning from the server reads again, and
/// what its strip says, to the second.
library;

import 'package:ansi/features/feast/domain/feast_live_read.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 12, 25, 1, 44);
DateTime _at(int seconds) => _t0.add(Duration(seconds: seconds));

void main() {
  test('opening, joined and read: no strip, and no read until something '
      'rings while nothing goes', () {
    final link = FeastLink.opening(
      _at(0),
    ).channelIs(FeastChannel.subscribed, _at(0)).readOk(_at(1));
    expect(link.strip(_at(60)), isA<FeastStripNone>());
    expect(link.nextReadAt(now: _at(1), going: false), isNull);
  });

  test('while a run goes, a safety read every 20 s, whatever the channel '
      'says: a socket that died silently is caught', () {
    final link = FeastLink.opening(
      _at(0),
    ).channelIs(FeastChannel.subscribed, _at(0)).readOk(_at(1));
    expect(link.nextReadAt(now: _at(1), going: true), _at(21));
  });

  test('a channel that is down reads every 20 s, run or not', () {
    final link = FeastLink.opening(_at(0)).readOk(_at(1));
    expect(link.nextReadAt(now: _at(1), going: false), _at(21));
  });

  test('a failed read tries again at 2, 4 and 8 s, then every 15 s', () {
    var link = FeastLink.opening(_at(0));
    final waits = <int>[];
    var now = _at(0);
    for (var i = 0; i < 6; i++) {
      link = link.readFailed(now);
      final next = link.nextReadAt(now: now, going: true)!;
      waits.add(next.difference(now).inSeconds);
      now = next;
    }
    expect(waits, [2, 4, 8, 15, 15, 15]);
    expect(feastRetryAfter(1), const Duration(seconds: 2));
  });

  test('the strip waits 3 s, so an ordinary rejoin never flickers it', () {
    var link = FeastLink.opening(
      _at(0),
    ).channelIs(FeastChannel.subscribed, _at(0)).readOk(_at(0));
    link = link.channelIs(FeastChannel.lost, _at(10));
    expect(link.strip(_at(12)), isA<FeastStripNone>());
    expect(link.stripChangesAt(), _at(13));
    // Rejoined within the grace, and read on the rejoin: nothing shown.
    link = link.channelIs(FeastChannel.subscribed, _at(12)).readOk(_at(12));
    expect(link.strip(_at(14)), isA<FeastStripNone>());
    expect(link.troubleSince, isNull);
  });

  test('reconnecting is grey while the last read is fresh, offline amber '
      'once it is 30 s old', () {
    var link = FeastLink.opening(
      _at(0),
    ).channelIs(FeastChannel.subscribed, _at(0)).readOk(_at(0));
    link = link.channelIs(FeastChannel.lost, _at(10)).readOk(_at(10));
    final grey = link.strip(_at(13));
    expect(grey, isA<FeastStripReconnecting>());
    expect((grey as FeastStripReconnecting).updatedAt, _at(10));
    expect(link.frozen(_at(13)), isFalse, reason: 'taps still send');
    expect(link.strip(_at(39)), isA<FeastStripReconnecting>());
    expect(link.strip(_at(40)), isA<FeastStripOffline>());
  });

  test('a failed read is amber at once after the grace, as of the last '
      'good one, and frozen', () {
    var link = FeastLink.opening(
      _at(0),
    ).channelIs(FeastChannel.subscribed, _at(0)).readOk(_at(5));
    link = link.channelIs(FeastChannel.lost, _at(20)).readFailed(_at(21));
    expect(link.strip(_at(22)), isA<FeastStripNone>());
    final amber = link.strip(_at(23));
    expect(amber, isA<FeastStripOffline>());
    expect((amber as FeastStripOffline).asOf, _at(5));
    expect(link.frozen(_at(23)), isTrue);
    // Back: the channel and a read, and the strip goes at once.
    link = link.channelIs(FeastChannel.subscribed, _at(30)).readOk(_at(30));
    expect(link.strip(_at(30)), isA<FeastStripNone>());
    expect(link.frozen(_at(30)), isFalse);
  });

  test('no read yet: never a strip (the screen says *Can’t reach Ansi*)', () {
    final link = FeastLink.opening(_at(0)).readFailed(_at(1));
    expect(link.unread, isTrue);
    expect(link.strip(_at(60)), isA<FeastStripNone>());
  });
}
