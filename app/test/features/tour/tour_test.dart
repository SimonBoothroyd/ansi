/// The welcome tour's stops and what a launch shows.
library;

import 'package:ansi/features/tour/domain/release_notes.dart';
import 'package:ansi/features/tour/domain/tour.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('welcomeTour', () {
    test('one home: the card that asks, then four stops', () {
      final tour = welcomeTour(homes: 1, home: 'Oak Road');

      expect(tour, hasLength(5));
      expect(tour.first.title, 'A quick look round?');
      expect(tour.first.line, '4 stops. Replay any time from Account.');
      expect(tour.first.skip, 'Not now');
      expect(tour.first.next, 'Show me');
      expect(tour.first.anchor, isNull);
      expect(tour.first.progress, isNull);
      expect(
        [for (final c in tour.skip(1)) c.anchor],
        ['nav.library', 'week.add', 'nav.cook', 'nav.shop'],
      );
      expect(tour[1].kicker, '1 of 4 · Library');
      expect(tour[2].title, 'Put a meal on a day');
      expect(
        tour[2].line,
        'A recipe, a food or a meal out, and who’s eating. Each day adds up '
        'its kcal. For a big meal, there’s ‘new feast’.',
      );
      expect(tour.last.kicker, '4 of 4 · Shop');
      expect(
        tour.last.line,
        'Everything the week’s meals need, by aisle. Mark what you have in '
        'At home?',
      );
      expect(tour.last.next, 'Done');
      expect(tour[1].next, 'Next');
      expect(tour[1].skip, 'Skip tour');
    });

    test('two homes add the home this person is in', () {
      final tour = welcomeTour(homes: 2, home: 'Lisbon');

      expect(tour.first.line, '5 stops. Replay any time from Account.');
      expect(tour.last.kicker, '5 of 5 · Account');
      expect(tour.last.title, 'You’re in Lisbon');
      expect(tour.last.anchor, 'account.homes');
      expect(tour.last.route, '/account');
      expect(tour.last.progress, (at: 5, of: 5));
      expect(tour[4].next, 'Next');
    });

    test('two homes with no name for this one stay at four', () {
      expect(welcomeTour(homes: 2), hasLength(5));
    });

    test('a replay leaves out the card that asks', () {
      final tour = welcomeTour(homes: 1, asking: false);

      expect(tour, hasLength(4));
      expect(tour.first.title, 'Your recipes');
      expect(tour.first.route, '/');
    });
  });

  group('launchFor', () {
    test(
      'a phone that has not had the welcome gets it, whatever the notes',
      () {
        expect(launchFor(const TourSeen(), releaseNotes), isA<LaunchWelcome>());
      },
    );

    test('after the welcome, the newest unseen note', () {
      final launch = launchFor(const TourSeen(welcome: true), releaseNotes);

      expect(launch, isA<LaunchNote>());
      expect((launch as LaunchNote).note.id, releaseNotes.first.id);
    });

    test('nothing once every note has been seen', () {
      final seen = TourSeen(
        welcome: true,
        notes: {for (final n in releaseNotes) n.id},
      );

      expect(launchFor(seen, releaseNotes), isA<LaunchNothing>());
    });

    test('a release with no note shows nothing', () {
      expect(
        launchFor(const TourSeen(welcome: true), const []),
        isA<LaunchNothing>(),
      );
    });
  });
}
