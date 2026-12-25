/// The timeline's layout of a plan: a lane per dish and only dishes, where
/// each task sits across its lane, the free time when no job needs hands and
/// the lane that says it, where each task is in the kitchen's words, the
/// oven's temperature, the kitchen's timers, and each dish's look under the
/// palette rule.
library;

import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_timeline.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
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

    test('a lane per dish with anything in the plan, and only dishes', () {
      final t = FeastTimeline.of(
        setup(
          (s) =>
              (s['dishes']! as List).add({'id': 'greens', 'title': 'Greens'}),
        ),
        plan(),
      );
      // The gravy only simmers, and still has its lane; the greens have
      // nothing in the plan, so none.
      expect(t.dishes, ['roast', 'yorks', 'gravy']);
    });

    test('a lane per dish, in the feast order, whoever cooks', () {
      final t = FeastTimeline.of(
        setup((s) => s['cooks'] = 4),
        plan((tasks) => tasks['y1']!['dish'] = 'gravy'),
      );
      expect(t.dishes, ['roast', 'yorks', 'gravy']);
      expect(t.dishTasks('gravy').map((x) => x.id), ['y1', 'g1']);
      expect(t.dishTasks('yorks').map((x) => x.id), ['y2']);
    });

    test("each dish's lane holds everything it has, in start order", () {
      final t = FeastTimeline.of(setup(), plan());
      expect(t.dishTasks('roast').map((x) => x.id), ['r1', 'r2', 'r3']);
      expect(t.dishTasks('yorks').map((x) => x.id), ['y1', 'y2']);
      expect(t.dishTasks('gravy').map((x) => x.id), ['g1']);
      expect(t.dishTasks('greens'), isEmpty);
      expect(t.hands.map((x) => x.id), ['y1', 'r1', 'r3']);
    });

    test('an oven nothing goes in gets no strip; two ovens are numbered', () {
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
      expect(t.ovens.single.title, 'Oven 1');

      final one = FeastTimeline.of(setup(), plan());
      expect(one.ovens.single.number, isNull);
      expect(one.ovens.single.title, 'Oven');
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
      FeastSlot slot(String id) =>
          t.slotOf(t.hands.firstWhere((x) => x.id == id));
      expect(all('y1'), (column: 0, of: 2));
      expect(all('r1'), (column: 1, of: 2));
      expect(all('r3'), (column: 0, of: 2));
      expect(all('r4'), (column: 1, of: 2));
      // In the dishes' own lanes, the batter and the roast are apart; the
      // two roast jobs at once split the roast's lane in two.
      expect(slot('y1'), FeastSlot.whole);
      expect(slot('r1'), FeastSlot.whole);
      expect(slot('r3'), const FeastSlot(left: 0, width: 0.5));
      expect(slot('r4'), const FeastSlot(left: 0.5, width: 0.5));
    });

    test('what cooks keeps its lane; a job for hands while it runs sits over '
        'its right side; two at once split the lane', () {
      FeastTimeline laidOut(
        void Function(Map<String, Map<String, Object?>>) e,
      ) => FeastTimeline.of(setup(), plan(e));
      FeastTask task(FeastTimeline t, String id) => [
        for (final d in t.dishes) ...t.dishTasks(d),
      ].firstWhere((x) => x.id == id);

      // Nothing at once: everything whole.
      final apart = laidOut((_) {});
      for (final id in ['r1', 'r2', 'r3']) {
        expect(apart.slotOf(task(apart, id)), FeastSlot.whole, reason: id);
      }
      expect(apart.overlaysOn(task(apart, 'r2')), isEmpty);

      // The roast is basted while it cooks.
      final baste = laidOut(
        (tasks) => tasks['b'] = {
          ...tasks['r1']!,
          'id': 'b',
          'label': 'Baste the roast',
          'start': '12:30',
          'minutes': 3,
        },
      );
      expect(baste.slotOf(task(baste, 'r2')), FeastSlot.whole);
      expect(
        baste.slotOf(task(baste, 'b')),
        const FeastSlot(
          left: 1 - kFeastOverWidth,
          width: kFeastOverWidth,
          over: true,
        ),
      );
      expect(baste.overlaysOn(task(baste, 'r2')).map((x) => x.id), ['b']);

      // Two jobs for hands at once over it: halves, never narrower.
      final two = laidOut((tasks) {
        tasks['b'] = {
          ...tasks['r1']!,
          'id': 'b',
          'start': '12:30',
          'minutes': 3,
        };
        tasks['c'] = {
          ...tasks['r1']!,
          'id': 'c',
          'start': '12:31',
          'minutes': 3,
        };
      });
      expect(
        two.slotOf(task(two, 'b')),
        const FeastSlot(left: 0, width: 0.5, over: true),
      );
      expect(
        two.slotOf(task(two, 'c')),
        const FeastSlot(left: 0.5, width: 0.5, over: true),
      );

      // Two things cooking at once for one dish share the lane.
      final both = laidOut(
        (tasks) => tasks['g2'] = {
          ...tasks['g1']!,
          'id': 'g2',
          'label': 'Onions caramelise',
          'start': '13:10',
          'minutes': 10,
          'station': {'hob': 2},
        },
      );
      expect(
        both.slotOf(task(both, 'g1')),
        const FeastSlot(left: 0, width: 0.5),
      );
      expect(
        both.slotOf(task(both, 'g2')),
        const FeastSlot(left: 0.5, width: 0.5),
      );
    });

    test('free time says how long in the first lane with nothing in it, '
        'and nowhere when every lane is busy', () {
      final t = FeastTimeline.of(
        setup(),
        plan(
          (tasks) => tasks['warm'] = {
            'id': 'warm',
            'dish': 'roast',
            'label': 'Tin warms',
            'kind': 'passive',
            'start': '11:40',
            'minutes': 10,
            'station': {'oven': 'main', 'shelf': 2, 'temp_c': 200},
            'sources': ['step:r1'],
          },
        ),
      );
      String? lane(String from) => t.freeLane(
        t.freeTime().firstWhere((g) => formatClock(g.start) == from),
      );
      // The roast's tin warms from 11:40; the batter starts at 11:45.
      expect(lane('11:40'), 'yorks');
      // 12:05 to 13:30: the roast, the Yorkshires and the gravy all cook.
      expect(lane('12:05'), isNull);
      expect(lane('13:45'), 'roast');
    });

    group("where each task is, in the kitchen's words", () {
      FeastTimeline timeline({
        required List<Map<String, Object?>> ovens,
        required Map<String, Object?> station,
      }) => FeastTimeline.of(
        setup((s) => (s['kitchen']! as Map)['ovens'] = ovens),
        plan(
          (tasks) => tasks
            ..clear()
            ..['t'] = {
              'id': 't',
              'dish': 'roast',
              'label': 'Roast cooks',
              'kind': 'passive',
              'start': '13:00',
              'minutes': 30,
              'station': station,
              'sources': ['step:r1'],
            },
        ),
      );
      String? said(FeastTimeline t, {HomeKitchen? kitchen}) =>
          t.placeOf(t.dishTasks('roast').single, kitchen: kitchen);
      Map<String, Object?> oven(String id, int place) => {
        'oven': id,
        'shelf': place,
        'temp_c': 200,
      };

      test("a shelf from the home's kitchen: two sheets to a shelf share "
          'its words', () {
        const home = HomeKitchen(ovens: [HomeOven(sheets: 2)]);
        final four = [
          {'id': 'oven', 'name': 'the oven', 'shelves': 4},
        ];
        for (final (place, words) in [
          (1, 'Oven · top shelf'),
          (2, 'Oven · top shelf'),
          (3, 'Oven · bottom shelf'),
          (4, 'Oven · bottom shelf'),
        ]) {
          expect(
            said(
              timeline(ovens: four, station: oven('oven', place)),
              kitchen: home,
            ),
            words,
          );
        }
      });

      test('three shelves have a middle; more are counted from the top', () {
        for (final (shelves, place, words) in [
          (3, 2, 'Oven · middle shelf'),
          (5, 2, 'Oven · shelf 2'),
          (5, 5, 'Oven · bottom shelf'),
          (1, 1, 'Oven'),
        ]) {
          expect(
            said(
              timeline(
                ovens: [
                  {'id': 'oven', 'name': 'the oven', 'shelves': shelves},
                ],
                station: oven('oven', place),
              ),
              kitchen: HomeKitchen(ovens: [HomeOven(shelves: shelves)]),
            ),
            words,
          );
        }
      });

      test('two ovens are numbered', () {
        const home = HomeKitchen(
          ovens: [HomeOven(shelves: 3), HomeOven(shelves: 1)],
        );
        final ovens = [
          {'id': 'oven-1', 'name': 'oven 1', 'shelves': 3},
          {'id': 'oven-2', 'name': 'oven 2', 'shelves': 1},
        ];
        expect(
          said(
            timeline(ovens: ovens, station: oven('oven-1', 1)),
            kitchen: home,
          ),
          'Oven 1 · top shelf',
        );
        expect(
          said(
            timeline(ovens: ovens, station: oven('oven-2', 1)),
            kitchen: home,
          ),
          'Oven 2',
        );
      });

      test("the plan's place when the home's kitchen is unknown or has "
          'changed since', () {
        final four = [
          {'id': 'oven', 'name': 'the oven', 'shelves': 4},
        ];
        final t = timeline(ovens: four, station: oven('oven', 3));
        expect(said(t), 'Oven · place 3');
        expect(
          said(t, kitchen: const HomeKitchen(ovens: [HomeOven(shelves: 3)])),
          'Oven · place 3',
        );
      });

      test('a ring; and a rest says no place', () {
        final ring = timeline(
          ovens: [
            {'id': 'oven', 'name': 'the oven', 'shelves': 2},
          ],
          station: {'hob': 3},
        );
        expect(said(ring), 'Hob · ring 3');
        final rest = FeastTimeline.of(
          setup(),
          plan(
            (tasks) => tasks['rest'] = {
              'id': 'rest',
              'dish': 'roast',
              'label': 'Roast rests',
              'kind': 'passive',
              'start': '13:05',
              'minutes': 10,
              'sources': ['step:r1'],
            },
          ),
        );
        expect(
          rest.placeOf(
            rest.dishTasks('roast').firstWhere((x) => x.id == 'rest'),
          ),
          isNull,
        );
      });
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
    });

    test('the Timers: everything that runs by itself, on a recipe timer or '
        'not', () {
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
      expect(t.timers.map((x) => x.id), ['r2', 'g1', 'rest', 'y2']);
      expect(t.runningAt(13 * 60 + 12).map((x) => x.id), ['rest', 'y2', 'g1']);
      expect(t.comingAfter(13 * 60 + 6).map((x) => x.id), ['y2']);
      expect(t.comingAfter(null).map((x) => x.id), ['r2', 'g1', 'rest', 'y2']);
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
