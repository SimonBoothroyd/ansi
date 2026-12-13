/// The release notes, the picker, and the release tour a note makes.
library;

import 'package:ansi/features/tour/domain/release_notes.dart';
import 'package:flutter_test/flutter_test.dart';

const _old = ReleaseNote(
  id: 'v0.40.0',
  title: 'Old',
  bullets: [NoteBullet(title: 'Fixes', line: 'Some.', mark: NoteMark.key)],
);

const _new = ReleaseNote(
  id: 'v0.41.0',
  title: 'New',
  bullets: [
    NoteBullet(
      title: 'Here',
      line: 'A door.',
      mark: NoteMark.house,
      anchor: 'nav.cook',
      route: '/cook',
    ),
    NoteBullet(title: 'Fixes', line: 'Some.', mark: NoteMark.key),
  ],
);

const _notes = [_new, _old];

void main() {
  group('noteToShow', () {
    test('the newest note not seen', () {
      expect(noteToShow(_notes, {}), _new);
      expect(noteToShow(_notes, {'v0.41.0'}), _old);
      expect(noteToShow(_notes, {'v0.41.0', 'v0.40.0'}), isNull);
    });

    test('showing a note marks it and every older one seen', () {
      expect(seenByShowing(_notes, _new), {'v0.41.0', 'v0.40.0'});
      expect(seenByShowing(_notes, _old), {'v0.40.0'});
    });
  });

  group('a note', () {
    test('kicker is the minor version', () {
      expect(_new.kicker, 'New in 0.41');
      expect(releaseNotes.first.kicker, 'New in 0.44');
    });

    test('a bullet without an anchor has no stop', () {
      expect(_new.stops.map((b) => b.title), ['Here']);
      expect(_new.tourButton, 'Take the tour · 1 stop');
      expect(_old.stops, isEmpty);
      expect(_old.tourButton, isNull);
      expect(_old.tour, isEmpty);
    });

    test('its tour walks the stops in order, counted against themselves', () {
      final tour = _new.tour;

      expect(tour, hasLength(1));
      expect(tour.single.kicker, 'New in 0.41 · 1 of 1');
      expect(tour.single.anchor, 'nav.cook');
      expect(tour.single.route, '/cook');
      expect(tour.single.skip, 'Skip');
      expect(tour.single.next, 'Done');
    });
  });

  group('the homes note', () {
    final homes = releaseNotes.first;

    test('is the newest note, and ships in v0.44.0', () {
      expect(homes.id, 'v0.44.0');
      expect(homes.title, 'Homes');
    });

    test('walks three stops; the Claude key has none', () {
      expect(homes.bullets, hasLength(4));
      expect(homes.tourButton, 'Take the tour · 3 stops');
      expect(homes.tour.map((c) => c.anchor), [
        'library.account',
        'account.homes',
        'account.homes',
      ]);
      expect(homes.tour.map((c) => c.kicker), [
        'New in 0.44 · 1 of 3',
        'New in 0.44 · 2 of 3',
        'New in 0.44 · 3 of 3',
      ]);
      expect(homes.tour.last.title, 'Say which home you’re in');
      expect(homes.bullets.last.onTheTour, isFalse);
    });

    test('draws the users glyph in its first line', () {
      expect(homes.bullets.first.line, contains(kUsersGlyph));
    });
  });

  test('ids are tags, newest first, each once', () {
    final ids = [for (final n in releaseNotes) n.id];
    expect(ids.toSet(), hasLength(ids.length));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^v\d+\.\d+\.0$')));
    }
    int minor(String id) => int.parse(id.split('.')[1]);
    for (var i = 1; i < ids.length; i++) {
      expect(minor(ids[i - 1]), greaterThan(minor(ids[i])));
    }
  });
}
