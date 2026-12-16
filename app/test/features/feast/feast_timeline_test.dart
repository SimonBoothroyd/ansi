/// The timeline's layout of a plan: the lanes it uses and hides, the
/// hands-on jobs by dish and side by side, the free time when no job needs
/// hands, the oven's temperature, the kitchen's timers, and each dish's look
/// under the palette rule.
library;

import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart';

void main() {
  group('feastDishLook', () {
    test('the five hues in turn, then striped, then dotted', () {
      for (var i = 0; i < 15; i++) {
        final look = feastDishLook(i);
        expect(look.hue, i % 5, reason: 'dish ${i + 1}');
        expect(
          look.pattern,
          i < 5
              ? FeastDishPattern.solid
              : i < 10
              ? FeastDishPattern.striped
              : FeastDishPattern.dotted,
          reason: 'dish ${i + 1}',
        );
      }
    });

    test('no sixth hue: a sixteenth dish starts the round again', () {
      expect(feastDishLook(15), feastDishLook(0));
      for (var i = 0; i < 40; i++) {
        expect(feastDishLook(i).hue, lessThan(kFeastDishHues));
      }
    });

    test('no two of the first fifteen dishes look the same', () {
      final looks = {for (var i = 0; i < 15; i++) feastDishLook(i)};
      expect(looks, hasLength(15));
    });
  });

  group('FeastTimeline.of', () {
    test('runs from a ten-minute line before the first task to one at or '
        'after the serving time', () {
      final t = FeastTimeline.of(setup(), plan());
      expect(formatClock(t.start), '11:40', reason: 'the batter at 11:45');
      expect(formatClock(t.end), '14:00');
    });

    test('a lane only for what the plan uses', () {
      // Three shelves and four rings in the kitchen; the plan uses shelf 1
      // and ring 1.
      final t = FeastTimeline.of(setup(), plan());
      expect(t.ovens.single.oven.id, 'main');
      expect(t.ovens.single.places, [1]);
      expect(t.rings, [1]);
      // The gravy only simmers: no hands, no lane of its own.
      expect(t.handDishes, ['roast', 'yorks']);
    });

    test('a lane per dish, in the feast order, whoever cooks', () {
      final t = FeastTimeline.of(
        setup((s) => s['cooks'] = 4),
        plan((tasks) => tasks['y1']!['dish'] = 'gravy'),
      );
      expect(t.handDishes, ['roast', 'gravy']);
      expect(t.dishHands('gravy').map((x) => x.id), ['y1']);
      expect(t.dishHands('yorks'), isEmpty);
    });

    test('an oven nothing goes in gets no lane', () {
      final t = FeastTimeline.of(
        setup(
          (s) => ((s['kitchen']! as Map)['ovens']! as List).add({
            'id': 'second',
            'name': 'the top oven',
            'shelves': 1,
          }),
        ),
        plan(),
      );
      expect(t.ovens.map((o) => o.oven.id), ['main']);
    });

    test('each lane holds its tasks in start order', () {
      final t = FeastTimeline.of(setup(), plan());
      expect(t.ovenTasks('main', 1).map((x) => x.id), ['r2', 'y2']);
      expect(t.ringTasks(1).map((x) => x.id), ['g1']);
      expect(t.dishHands('roast').map((x) => x.id), ['r1', 'r3']);
      expect(t.dishHands('yorks').map((x) => x.id), ['y1']);
      expect(t.hands.map((x) => x.id), ['y1', 'r1', 'r3']);
      expect(t.ovenTasks('main', 2), isEmpty);
    });

    test('free time runs from the top to the serving time, when no job '
        'anywhere needs hands', () {
      final t = FeastTimeline.of(setup(), plan());
      String said(FeastGap g) =>
          '${formatClock(g.start)}-${formatClock(g.end)}';
      // The batter 11:45–11:55, the roast in 12:00–12:05, carving
      // 13:30–13:45.
      expect(t.freeTime().map(said), [
        '11:40-11:45',
        '11:55-12:00',
        '12:05-13:30',
        '13:45-14:00',
      ]);
    });

    test('a gap shorter than two minutes is not free time, and overlapping '
        'jobs count once', () {
      final t = FeastTimeline.of(
        setup(),
        plan((tasks) {
          tasks['r3']!['start'] = '12:06';
          tasks['r3']!['minutes'] = 10;
          tasks['extra'] = {
            ...tasks['r3']!,
            'id': 'extra',
            'start': '12:10',
            'minutes': 5,
          };
        }),
      );
      final gaps = t.freeTime();
      expect(gaps.map((g) => '${formatClock(g.start)}-${formatClock(g.end)}'), [
        '11:40-11:45',
        '11:55-12:00',
        '12:16-14:00',
      ]);
    });

    test('jobs at the same time sit side by side, one run at a time', () {
      final t = FeastTimeline.of(
        setup(),
        plan((tasks) {
          // The roast goes in while the batter is whisked, and is carved
          // while another roast job runs beside it.
          tasks['r1']!['start'] = '11:50';
          tasks['r4'] = {
            ...tasks['r3']!,
            'id': 'r4',
            'label': 'Make the sauce',
            'start': '13:35',
            'minutes': 5,
            'after': <String>[],
          };
        }),
      );
      FeastSide all(String id) =>
          t.sideInAll(t.hands.firstWhere((x) => x.id == id));
      FeastSide dish(String id) =>
          t.sideInDish(t.hands.firstWhere((x) => x.id == id));
      expect(all('y1'), (column: 0, of: 2));
      expect(all('r1'), (column: 1, of: 2));
      expect(all('r3'), (column: 0, of: 2));
      expect(all('r4'), (column: 1, of: 2));
      // In the dishes' own lanes, the batter and the roast are apart.
      expect(dish('y1'), (column: 0, of: 1));
      expect(dish('r1'), (column: 0, of: 1));
      expect(dish('r4'), (column: 1, of: 2));
    });

    test('a job takes the leftmost column free at its start', () {
      FeastSide side(String id, Map<String, (int, int)> jobs) {
        final t = FeastTimeline.of(
          setup((s) => s['cooks'] = 3),
          plan((tasks) {
            for (final MapEntry(:key, :value) in jobs.entries) {
              tasks[key] = {
                ...tasks['y1']!,
                'id': key,
                'start': formatClock(value.$1),
                'minutes': value.$2,
              };
            }
          }),
        );
        return t.sideInAll(t.hands.firstWhere((x) => x.id == id));
      }

      // b 11:00–11:10 ends first, so it is laid first; a 11:00–11:30 goes
      // beside it, and c 11:10–11:20 takes the column b leaves.
      final jobs = {'a': (660, 30), 'b': (660, 10), 'c': (670, 10)};
      expect(side('b', jobs), (column: 0, of: 2));
      expect(side('a', jobs), (column: 1, of: 2));
      expect(side('c', jobs), (column: 0, of: 2));
    });

    test("the oven's temperature: one span per figure, with the change", () {
      final t = FeastTimeline.of(setup(), plan());
      final spans = t.ovens.single.spans;
      expect(
        [
          for (final s in spans)
            [
              formatClock(s.start),
              formatClock(s.end),
              s.fromC ?? 'on',
              s.tempC,
            ].join(' '),
        ],
        ['12:05 13:05 on 200', '13:10 13:30 200 220'],
      );
    });

    test('the oven stays on between two uses at one figure', () {
      final t = FeastTimeline.of(
        setup(),
        plan((tasks) {
          final y2 = tasks['y2']!;
          y2['station'] = {'oven': 'main', 'shelf': 2, 'temp_c': 200};
        }),
      );
      final spans = t.ovens.single.spans;
      expect(spans, hasLength(1));
      expect(formatClock(spans.single.start), '12:05');
      expect(formatClock(spans.single.end), '13:30');
      expect(t.ovens.single.places, [1, 2]);
    });

    test('the Timers: what is on a recipe timer, and what waits alone with '
        'no station', () {
      final t = FeastTimeline.of(
        setup(),
        plan((tasks) {
          tasks['rest'] = {
            'id': 'rest',
            'dish': 'roast',
            'label': 'Roast rests',
            'kind': 'passive',
            'start': '13:05',
            'minutes': 10,
            'after': ['r2'],
            'sources': ['step:r1'],
          };
        }),
      );
      expect(t.timers.map((x) => x.id), ['rest', 'y2']);
      expect(t.runningAt(13 * 60 + 12).map((x) => x.id), ['rest', 'y2']);
      expect(t.comingAfter(13 * 60 + 6).map((x) => x.id), ['y2']);
      expect(t.comingAfter(null).map((x) => x.id), ['rest', 'y2']);
    });

    test("the phone's thin bars: every dish with something cooking or "
        'timed, in dish order', () {
      final t = FeastTimeline.of(setup(), plan());
      expect(t.railDishes, ['roast', 'yorks', 'gravy']);
      expect(t.rails('roast').map((x) => x.id), ['r2']);
    });

    test('the first pan on is the first heat that is not an empty oven '
        'warming up', () {
      final t = FeastTimeline.of(
        setup(),
        plan((tasks) {
          tasks['pre'] = {
            'id': 'pre',
            'dish': 'roast',
            'label': 'Oven heats',
            'kind': 'passive',
            'start': '11:50',
            'minutes': 15,
            'station': {'oven': 'main', 'shelf': 3, 'temp_c': 200},
            'sources': ['step:r1'],
          };
        }),
      );
      expect(formatClock(t.firstHeat!), '12:05');
    });

    test('a dish that goes straight in on a timer is the first pan on', () {
      final t = FeastTimeline.of(
        setup(),
        plan((tasks) {
          tasks['pre'] = {
            'id': 'pre',
            'dish': 'roast',
            'label': 'Roast the nut roast',
            'kind': 'passive',
            'start': '11:50',
            'minutes': 15,
            'station': {'oven': 'main', 'shelf': 3, 'temp_c': 200},
            'sources': ['step:r1'],
            'timer': {'low_seconds': 900, 'high_seconds': 900},
          };
        }),
      );
      expect(formatClock(t.firstHeat!), '11:50');
    });

    test("a rail's letter is the dish's first, or its first two when another "
        'dish shares it', () {
      final t = FeastTimeline.of(
        setup(
          (s) =>
              (s['dishes']! as List).add({'id': 'greens', 'title': 'Greens'}),
        ),
        plan(),
      );
      expect(t.letterOf('roast'), 'V');
      expect(t.letterOf('yorks'), 'Y');
      expect(t.letterOf('gravy'), 'Gr');
      expect(t.letterOf('greens'), 'Gr');
    });

    test('a dish takes its look from its place in the feast', () {
      final t = FeastTimeline.of(setup(), plan());
      expect(t.lookOf('roast'), feastDishLook(0));
      expect(t.lookOf('gravy'), feastDishLook(2));
      expect(t.dishTitle('yorks'), 'Yorkshires');
    });
  });
}
