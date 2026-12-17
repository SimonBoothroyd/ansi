/// The web app's rule for a new release (`features/release/domain`).
library;

import 'package:ansi/features/release/domain/release.dart';
import 'package:flutter_test/flutter_test.dart';

ReleaseMove _move({
  String running = '0.47.0',
  String? live = '0.48.0',
  ReleaseCheck why = ReleaseCheck.returned,
  bool safe = true,
  String? reloadedFor,
}) => releaseMove(
  running: running,
  live: live,
  why: why,
  safe: safe,
  reloadedFor: reloadedFor,
);

void main() {
  group('a different release is out of date', () {
    test('newer or older alike: a rollback reloads too', () {
      expect(releaseDiffers(running: '0.47.0', live: '0.48.0'), isTrue);
      expect(releaseDiffers(running: '0.48.0', live: '0.47.0'), isTrue);
      expect(releaseDiffers(running: '0.48.0', live: '0.48.0'), isFalse);
    });

    test('a local build, or no answer, never is', () {
      expect(releaseDiffers(running: '', live: '0.48.0'), isFalse);
      expect(releaseDiffers(running: '0.48.0', live: null), isFalse);
      expect(releaseDiffers(running: '0.48.0', live: ''), isFalse);
    });
  });

  group('what a check does', () {
    test('back in front at a safe moment: reload', () {
      expect(_move(), ReleaseMove.reload);
    });

    test('back in front over something open: the strip', () {
      expect(_move(safe: false), ReleaseMove.strip);
    });

    test('the half-hourly check and a refusal never reload on their own', () {
      expect(_move(why: ReleaseCheck.timer), ReleaseMove.strip);
      expect(_move(why: ReleaseCheck.refusal), ReleaseMove.strip);
    });

    test('already reloaded for this release and still old: the strip, not '
        'a loop', () {
      expect(_move(reloadedFor: '0.48.0'), ReleaseMove.strip);
      // A later release reloads again.
      expect(_move(live: '0.49.0', reloadedFor: '0.48.0'), ReleaseMove.reload);
    });

    test('the same release: nothing', () {
      expect(_move(live: '0.47.0'), ReleaseMove.none);
      expect(_move(live: null), ReleaseMove.none);
    });
  });

  group('the safe moment', () {
    bool safe({
      String path = '/week',
      bool overlaid = false,
      int writing = 0,
      bool ringing = false,
      bool typing = false,
    }) => releaseMomentSafe(
      path: path,
      overlaid: overlaid,
      writing: writing,
      ringing: ringing,
      typing: typing,
    );

    test('a tab root with nothing open is safe', () {
      for (final path in ['/', '/week', '/cook', '/shop']) {
        expect(safe(path: path), isTrue, reason: path);
      }
    });

    test('a pushed page, a form or the feast planning is not', () {
      expect(safe(path: '/recipes/r1/edit'), isFalse);
      expect(safe(path: '/feasts/f1/planning'), isFalse);
      expect(safe(path: '/sign-in'), isFalse);
    });

    test('a sheet or dialog, a write on its way, a ringing timer or a '
        'field being typed in is not', () {
      expect(safe(overlaid: true), isFalse);
      expect(safe(writing: 1), isFalse);
      expect(safe(ringing: true), isFalse);
      expect(safe(typing: true), isFalse);
    });
  });

  group('version.json', () {
    test('names the release', () {
      expect(
        releaseFromVersionJson(
          '{"app_name":"ansi","version":"0.48.0","build_number":"212",'
          '"package_name":"ansi"}',
        ),
        '0.48.0',
      );
    });

    test('anything else names none', () {
      expect(releaseFromVersionJson('<html>'), isNull);
      expect(releaseFromVersionJson('[]'), isNull);
      expect(releaseFromVersionJson('{"version":""}'), isNull);
      expect(releaseFromVersionJson('{"version":48}'), isNull);
    });
  });
}
