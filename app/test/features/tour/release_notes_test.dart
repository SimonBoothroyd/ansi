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
      expect(releaseNotes.first.kicker, 'New in 0.53');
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

  test('the newest says how to make ahead, with a stop at the way in', () {
    final note = releaseNotes.first;
    expect(note.id, 'v0.53.0');
    expect(note.title, 'Made ahead');
    expect(note.bullets.map((b) => b.title), [
      'Make a batch',
      'Recipes use the jar',
      'Say when it’s all gone',
    ]);
    expect(note.stops.single.anchor, 'week.add');
    expect(note.stops.single.route, '/week');
    expect(note.tourButton, 'Take the tour · 1 stop');
  });

  group('the notes on cooking from a plan', () {
    test('the feast editing one says how to put in, take out and change '
        'it', () {
      final note = releaseNotes[1];
      expect(note.id, 'v0.51.0');
      expect(note.title, 'Feast timers and editing');
      expect(note.bullets.map((b) => b.title), [
        'You start the timers',
        'You can edit the plan',
        'If something goes in late',
      ]);
      expect(note.stops, isEmpty);
      expect(note.tourButton, isNull);
    });

    test('the one before is read on the sheet only', () {
      final note = releaseNotes[2];
      expect(note.id, 'v0.50.0');
      expect(note.title, 'A feast you can read');
      expect(note.bullets.map((b) => b.title), [
        'The plan opens on Steps',
        'Ingredients, to get out',
        'The lanes are under Timeline',
      ]);
      expect(note.stops, isEmpty);
      expect(note.tourButton, isNull);
    });
  });

  group('the feast note', () {
    final feast = releaseNotes.firstWhere((n) => n.id == 'v0.45.0');

    test('ships in v0.45.0', () {
      expect(feast.id, 'v0.45.0');
      expect(feast.kicker, 'New in 0.45');
      expect(feast.title, 'Feast');
    });

    test('says five things, as signed off', () {
      expect(
        [for (final b in feast.bullets) (b.title, b.line, b.mark)],
        [
          (
            'Make a feast',
            'Start one from ‘new feast’ on any day. Add the dishes, when you '
                'eat and how many are cooking.',
            NoteMark.utensils,
          ),
          (
            'Claude works out the timings',
            'Prep first, then every step on the clock. It only asks about '
                'clashes, like one oven wanted at two temperatures.',
            NoteMark.sparkles,
          ),
          (
            'Cook from the plan',
            'Once it’s planned, its name on the Week opens the plan. Tick off '
                'each job as you go. The card at the top says what’s next.',
            NoteMark.listChecks,
          ),
          (
            'Your kitchen is on Account',
            'Ovens, shelves and hob rings, set once for each home. Claude '
                'plans around them.',
            NoteMark.chefHat,
          ),
          (
            'A card for each home',
            'Yours opens with its week, money and kitchen. Usual portions '
                'go up in quarters, or type your own.',
            NoteMark.house,
          ),
        ],
      );
    });

    test('walks three stops, none of them needing a feast planned', () {
      expect(feast.tourButton, 'Take the tour · 3 stops');
      final tour = feast.tour;
      expect(tour.map((c) => c.title), [
        'Make a feast',
        'Cook from the plan',
        'Your kitchen is on Account',
      ]);
      expect(tour.map((c) => c.kicker), [
        'New in 0.45 · 1 of 3',
        'New in 0.45 · 2 of 3',
        'New in 0.45 · 3 of 3',
      ]);
      // The plan has no page a note can name, so it is told on the door.
      expect(tour.map((c) => c.anchor), [
        'week.feast',
        'week.feast',
        'account.kitchen',
      ]);
      expect(tour.map((c) => c.route), ['/week', '/week', '/account']);
      for (final c in tour) {
        expect(c.route, isNot(contains('/feasts')), reason: c.title);
      }
      expect(tour.map((c) => c.next), ['Next', 'Next', 'Done']);
    });

    test('the timings and Account are read on the sheet only', () {
      expect(
        [
          for (final b in feast.bullets)
            if (!b.onTheTour) b.title,
        ],
        ['Claude works out the timings', 'A card for each home'],
      );
    });
  });

  group('the homes note', () {
    final homes = releaseNotes.firstWhere((n) => n.id == 'v0.44.0');

    test('ships in v0.44.0', () {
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
