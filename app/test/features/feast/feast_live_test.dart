import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart' as fx;

int at(String clock) => parseClock(clock);

FeastNowCard card(String now, {Map<String, String> ticked = const {}}) =>
    feastNow(
      fx.plan(),
      now: at(now),
      ticked: {for (final e in ticked.entries) e.key: at(e.value)},
    );

void main() {
  // The fixture's jobs for hands: y1 11:45–11:55, r1 12:00–12:05, r3
  // 13:30–13:45. Its one timer is y2, 13:10–13:30.

  group('+1 min', () {
    test('lengthens its timer everywhere, the start unmoved', () {
      final live = FeastLive(
        nudges: [
          FeastNudge(id: 'a', minutes: 10, kept: const {}, at: DateTime(1)),
        ],
        extended: const {'y2': 2},
      );
      final y2 = live.apply(fx.plan()).taskById('y2')!;
      expect(y2.start, at('13:20'), reason: 'the nudge moved it');
      expect(y2.end, at('13:42'), reason: 'and the minutes lengthened it');
    });

    test('is one minute, or a whole minute from now once over', () {
      final end = DateTime(2026, 12, 25, 13, 30);
      expect(feastExtraMinutes(end: end, now: DateTime(2026, 12, 25, 13)), 1);
      expect(feastExtraMinutes(end: end, now: end), 1);
      expect(
        feastExtraMinutes(end: end, now: DateTime(2026, 12, 25, 13, 31, 20)),
        3,
        reason: '13:31:20 + 1 min, rounded out: 13:33',
      );
    });
  });

  group('the nudges, replayed', () {
    test('each moves what it did not keep, in order', () {
      final live = FeastLive(
        nudges: [
          FeastNudge(id: 'a', minutes: 10, kept: const {'y1'}, at: DateTime(1)),
          FeastNudge(
            id: 'b',
            minutes: -5,
            kept: const {'y1', 'r1'},
            at: DateTime(2),
          ),
        ],
      );
      final moved = live.apply(fx.plan());
      expect(moved.taskById('y1')!.start, at('11:45'), reason: 'kept twice');
      expect(moved.taskById('r1')!.start, at('12:10'), reason: 'kept once');
      expect(moved.taskById('r3')!.start, at('13:35'), reason: 'both');
      expect(live.nudgedBy, 5);
    });

    test('none leaves the plan as saved', () {
      final plan = fx.plan();
      expect(FeastLive.none.apply(plan).taskById('r3')!.start, at('13:30'));
    });

    test('a nudge keeps what has started and what is ticked', () {
      final kept = feastKeptAt(fx.plan(), now: at('12:00'), ticked: {'r3'});
      expect(kept, {'y1', 'r1', 'r3'});
    });

    test('a tick reads in the feast day’s minutes', () {
      final day = DateTime(2026, 12, 25);
      final live = FeastLive(ticks: {'y1': DateTime(2026, 12, 25, 11, 52, 40)});
      expect(live.ticksOn(day), {'y1': at('11:52')});
      expect(feastMinuteOf(DateTime(2026, 12, 24, 23), day), -60);
    });
  });

  group('the Now card', () {
    test('a job under way, how far through, and what is next', () {
      final c = card('11:50');
      expect(c.kind, FeastNowKind.doing);
      expect(c.jobs.single.id, 'y1');
      expect(c.minutes, 5);
      expect(c.progress, 0.5);
      expect(c.next!.at, at('12:00'));
      expect(c.next!.tasks.single.id, 'r1');
      expect(c.after!.tasks.single.id, 'r3');
      expect(c.afterNext, isNull);
    });

    test('free time until the next job, the bar from the last one’s end', () {
      final c = card('12:20', ticked: {'y1': '11:55', 'r1': '12:05'});
      expect(c.kind, FeastNowKind.free);
      expect(c.minutes, at('13:30') - at('12:20'));
      expect(c.progress, closeTo(15 / 85, 1e-9));
      expect(c.next!.tasks.single.id, 'r3');
    });

    test('before the first job there is no bar to fill', () {
      final c = card('11:00');
      expect(c.kind, FeastNowKind.free);
      expect(c.minutes, 45);
      expect(c.progress, isNull);
    });

    test('a job unticked by its end keeps the card, in amber', () {
      final c = card('11:57');
      expect(c.kind, FeastNowKind.over);
      expect(c.jobs.single.id, 'y1');
      expect(c.minutes, 2);
      expect(c.next!.tasks.single.id, 'r1');
    });

    test('ticked early: how far ahead, until its end comes round', () {
      final c = card('11:53', ticked: {'y1': '11:52'});
      expect(c.kind, FeastNowKind.ahead);
      expect(c.minutes, 3);
      expect(c.next!.at, at('12:00'));
      expect(card('11:55', ticked: {'y1': '11:52'}).kind, FeastNowKind.free);
    });

    test('ahead names the job still going beside it', () {
      final plan = fx.plan(
        (t) => t['x'] = {
          'id': 'x',
          'dish': 'gravy',
          'label': 'Chop the onions',
          'kind': 'hands',
          'start': '11:45',
          'minutes': 15,
          'sources': ['line:g1'],
        },
      );
      final c = feastNow(plan, now: at('11:52'), ticked: {'y1': at('11:51')});
      expect(c.kind, FeastNowKind.ahead);
      expect(c.jobs.single.id, 'x');
    });

    test('a ticked job never comes up again, whenever it was due', () {
      final c = card('11:50', ticked: {'r1': '11:40'});
      expect(c.next!.tasks.single.id, 'r3');
    });

    test('nothing left is done', () {
      final c = card(
        '13:50',
        ticked: {'y1': '11:55', 'r1': '12:05', 'r3': '13:45'},
      );
      expect(c.kind, FeastNowKind.done);
    });

    test('jobs due together are one group, named together', () {
      final plan = fx.plan(
        (t) => t['x'] = {
          'id': 'x',
          'dish': 'yorks',
          'label': 'Push the Yorkshires’ centres down',
          'kind': 'hands',
          'start': '13:30',
          'minutes': 2,
          'sources': ['step:y1'],
        },
      );
      final c = feastNow(plan, now: at('12:10'), ticked: const {});
      expect(c.next!.tasks.map((t) => t.id), ['r3', 'x']);
      expect(
        feastJobsLine(c.next!.tasks),
        'Rest and carve, and push the Yorkshires’ centres down',
      );
    });
  });

  group('what starts itself', () {
    test('a timer runs from its start to its end, unless ticked', () {
      List<String> due(String now, [Set<String> ticked = const {}]) => [
        for (final t in feastTimersDue(fx.plan(), now: at(now), ticked: ticked))
          t.id,
      ];
      expect(due('13:09'), isEmpty);
      expect(due('13:10'), ['y2']);
      expect(due('13:29'), ['y2']);
      expect(due('13:30'), isEmpty);
      expect(due('13:15', {'y2'}), isEmpty);
    });

    test('a job’s start-by prompt, once its start comes round', () {
      List<String> starting(String from, String to) => [
        for (final t in feastJobsStarting(
          fx.plan(),
          from: at(from),
          to: at(to),
          ticked: {'r3'},
        ))
          t.id,
      ];
      expect(starting('11:44', '11:45'), ['y1']);
      expect(starting('11:45', '11:59'), isEmpty);
      expect(starting('11:00', '12:00'), ['y1', 'r1']);
      expect(starting('13:00', '14:00'), isEmpty, reason: 'r3 is ticked');
    });

    test(
      'the timers ring; a job for hands or a place on the stove does not',
      () {
        final plan = fx.plan();
        expect(
          [
            for (final t in plan.tasks)
              if (t.rings) t.id,
          ],
          ['y2'],
        );
        expect(
          FeastTask.fromJson(const {
            'id': 'rest',
            'dish': 'roast',
            'label': 'Rest',
            'kind': 'passive',
            'start': '13:45',
            'minutes': 10,
          }, 't').rings,
          isTrue,
          reason: 'a rest has no place and still rings',
        );
      },
    );
  });

  test('one job’s words stand alone', () {
    expect(feastJobsLine(fx.plan().tasks.take(1).toList()), 'Roast in');
    expect(
      feastJobsLine([
        fx.plan().taskById('r1')!,
        FeastTask.fromJson(const {
          'id': 'o',
          'dish': 'roast',
          'label': 'OK the oven',
          'kind': 'hands',
          'start': '12:00',
          'minutes': 1,
        }, 't'),
      ]),
      'Roast in, and OK the oven',
    );
  });
}
