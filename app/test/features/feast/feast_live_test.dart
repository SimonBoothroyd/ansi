import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_now.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_steps.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart' as fx;

final day = DateTime(2026, 12, 25);

int at(String clock) => parseClock(clock);

/// [clock] on the feast's day.
DateTime on(String clock) => day.add(Duration(minutes: at(clock)));

Map<String, DateTime> times(Map<String, String> clocks) => {
  for (final e in clocks.entries) e.key: on(e.value),
};

/// The fixture's kitchen at [now].
FeastKitchenNow kitchen(
  String now, {
  Map<String, String> ticked = const {},
  Map<String, String> started = const {},
  FeastPlan? plan,
}) {
  final live = FeastLive(ticks: times(ticked), starts: times(started));
  return FeastKitchenNow(
    plan: live.apply(plan ?? fx.plan(), day: day),
    live: live,
    serveAt: at('14:00'),
    now: at(now),
  );
}

/// The Now card with the roast and the Yorkshires in at their times, so only
/// the work for hands is asked about.
FeastNowCard card(
  String now, {
  Map<String, String> ticked = const {},
  Map<String, String>? started,
  FeastPlan? plan,
}) {
  final k = kitchen(
    now,
    ticked: ticked,
    started:
        started ??
        {
          if (at(now) >= at('12:05')) 'r2': '12:05',
          if (at(now) >= at('13:00')) 'g1': '13:00',
          if (at(now) >= at('13:10')) 'y2': '13:10',
        },
    plan: plan,
  );
  return feastNow(k, ticked: k.live.ticksOn(day));
}

void main() {
  // The fixture's jobs for hands: y1 11:45–11:55, r1 12:00–12:05, r3
  // 13:30–13:45. The roast (r2) cooks 12:05–13:05 and the Yorkshires (y2)
  // 13:10–13:30.

  group('+1 min', () {
    test('lengthens its timer everywhere, the start unmoved', () {
      final live = FeastLive(
        nudges: [
          FeastNudge(id: 'a', minutes: 10, kept: const {}, at: DateTime(1)),
        ],
        extended: const {'y2': 2},
      );
      final y2 = live.apply(fx.plan(), day: day).taskById('y2')!;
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
      final moved = live.apply(fx.plan(), day: day);
      expect(moved.taskById('y1')!.start, at('11:45'), reason: 'kept twice');
      expect(moved.taskById('r1')!.start, at('12:10'), reason: 'kept once');
      expect(moved.taskById('r3')!.start, at('13:35'), reason: 'both');
      expect(live.nudgedBy, 5);
    });

    test('none leaves the plan as saved', () {
      final plan = fx.plan();
      expect(
        FeastLive.none.apply(plan, day: day).taskById('r3')!.start,
        at('13:30'),
      );
    });

    test('a tick reads in the feast day’s minutes', () {
      final day = DateTime(2026, 12, 25);
      final live = FeastLive(ticks: {'y1': DateTime(2026, 12, 25, 11, 52, 40)});
      expect(live.ticksOn(day), {'y1': at('11:52')});
      expect(feastMinuteOf(DateTime(2026, 12, 24, 23), day), -60);
    });
  });

  group('a start', () {
    test('runs its whole time from the tap, to the second', () {
      final live = FeastLive(
        starts: {'y2': DateTime(2026, 12, 25, 13, 16, 40)},
        nudges: [
          FeastNudge(id: 'a', minutes: 6, kept: const {'y2'}, at: day),
        ],
      );
      final y2 = live.apply(fx.plan(), day: day).taskById('y2')!;
      expect(y2.start, at('13:16'));
      expect(live.endOf(y2, day), DateTime(2026, 12, 25, 13, 36, 40));
    });

    test('late, moves what has not started, and dinner, by what it costs', () {
      final k = kitchen(
        '13:16',
        ticked: {'y1': '11:55', 'r1': '12:05', 'r2': '13:05'},
        started: {'r2': '12:05'},
      );
      final tap = k.starting(k.plan.taskById('y2')!);
      expect(tap.starts, {'y2'});
      // y2 is on the table's own time: 13:16 + 20 min is before 14:00, and
      // nothing waits on it.
      expect(tap.slip, 0);

      final late = kitchen(
        '12:20',
        ticked: {'y1': '11:55', 'r1': '12:05'},
        plan: fx.plan((t) => t['r3']!['start'] = '13:05'),
      );
      final roast = late.starting(late.plan.taskById('r2')!);
      expect(roast.slip, 15, reason: 'carving waits on the roast');
      expect(roast.kept, containsAll(['r1', 'r2', 'y1']));
      expect(roast.kept, isNot(contains('r3')));
      expect(roast.slipKey, 'start:r2');
    });

    test('early, moves nothing earlier', () {
      final k = kitchen('12:58', started: {'r2': '12:05'});
      expect(k.starting(k.plan.taskById('y2')!).slip, 0);
    });

    test('past the table’s time, dinner waits for it', () {
      final k = kitchen('13:50');
      expect(k.starting(k.plan.taskById('y2')!).slip, 10);
    });

    test('puts in what heated for it, and the oven it needed', () {
      final plan = fx.plan(
        (t) => t
          ..['on'] = {
            'id': 'on',
            'dish': 'yorks',
            'label': 'Oven on',
            'kind': 'passive',
            'start': '11:00',
            'minutes': 10,
            'station': {'oven': 'main', 'shelf': 3, 'temp_c': 200},
          },
      );
      final k = kitchen('12:05', plan: plan);
      final tap = k.starting(k.plan.taskById('r2')!);
      expect(tap.finishes, {'on'}, reason: 'something is in it, so it is on');
    });
  });

  group('It’s out', () {
    FeastPlan resting() => fx.plan(
      (t) => t
        ..['rest'] = {
          'id': 'rest',
          'dish': 'roast',
          'label': 'Rest the roast',
          'kind': 'passive',
          'start': '13:05',
          'minutes': 15,
          'after': ['r2'],
        }
        ..['r3']!['after'] = ['rest'],
    );

    test('starts the rest that waited on it, with no tap of its own', () {
      final k = kitchen('13:05', started: {'r2': '12:05'}, plan: resting());
      final rest = feastSteps(k.plan).firstWhere((s) => s.task.id == 'rest');
      expect(feastStartsItself(rest, k), isTrue);
      final tap = k.finishing(k.plan.taskById('r2')!);
      expect(tap.finishes, {'r2'});
      expect(tap.starts, {'rest'});
      expect(tap.slip, 0);
    });

    test('undone, takes the rest’s start back with it', () {
      final k = kitchen(
        '13:07',
        ticked: {'r2': '13:05'},
        started: {'r2': '12:05', 'rest': '13:05'},
        plan: resting(),
      );
      final undo = k.undoing(k.plan.taskById('r2')!);
      expect(undo.finishes, {'r2'});
      expect(undo.starts, {'rest'}, reason: 'and the roast is in again');
    });

    test('five more minutes move only what they cost', () {
      final k = kitchen('13:05', started: {'r2': '12:05'}, plan: resting());
      final roast = k.plan.taskById('r2')!;
      expect(k.extending(roast, 5).slip, 5);
      expect(k.extending(roast, 5).kept, contains('r2'));
    });
  });

  group('the edits, replayed', () {
    test('the last change to a task stands, and nudges move it still', () {
      final y1 = fx.plan().taskById('y1')!;
      final live = FeastLive(
        edits: [
          FeastEdit(
            id: 'a',
            at: DateTime(1),
            changes: {'y1': y1.movedTo(at('11:00')), 'r1': null},
          ),
          FeastEdit(
            id: 'b',
            at: DateTime(2),
            changes: {
              'y1': y1.movedTo(at('11:20')),
              'new': y1.copyWith(label: 'x'),
            },
            serveAt: at('14:10'),
          ),
        ],
        nudges: [
          FeastNudge(id: 'n', minutes: 5, kept: const {}, at: DateTime(3)),
        ],
      );
      final plan = live.apply(fx.plan(), day: day);
      expect(plan.taskById('y1')!.start, at('11:25'));
      expect(plan.taskById('r1'), isNull);
      expect(plan.tasks, hasLength(fx.plan().tasks.length));
      expect(live.serveAt(at('14:00')), at('14:15'));
    });
  });

  group('the Now card', () {
    test('a job under way, how far through, and what is next', () {
      final c = card('11:50');
      expect(c.kind, FeastNowKind.doing);
      expect(c.jobs.single.task.id, 'y1');
      expect(c.minutes, 5);
      expect(c.progress, 0.5);
      expect(c.next!.at, at('12:00'));
      expect(c.next!.steps.single.task.id, 'r1');
      expect(c.after!.steps.single.id, 'r2', reason: 'the roast goes in');
      expect(c.afterNext!.steps.single.id, 'g1');
    });

    test('free time until the next step, the bar from the last', () {
      final c = card('12:20', ticked: {'y1': '11:55', 'r1': '12:05'});
      expect(c.kind, FeastNowKind.free);
      expect(c.next!.steps.single.id, 'g1');
      expect(c.minutes, at('13:00') - at('12:20'));
      expect(c.progress, closeTo(15 / 55, 1e-9));
    });

    test('what is due to go in leads, until someone says it is', () {
      final c = card(
        '12:08',
        ticked: {'y1': '11:55', 'r1': '12:05'},
        started: {},
      );
      expect(c.kind, FeastNowKind.act);
      expect(c.act!.id, 'r2');
      expect(c.act!.does, 'It’s in');
      expect(c.minutes, 3);
    });

    test('what has to come out leads everything', () {
      final c = card(
        '13:12',
        ticked: {'y1': '11:55', 'r1': '12:05'},
        started: {'r2': '12:05', 'g1': '13:00', 'y2': '13:10'},
      );
      expect(c.act!.id, 'r2-out');
      expect(c.act!.does, 'It’s out');
      expect(c.minutes, 7);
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
      expect(c.jobs.single.task.id, 'y1');
      expect(c.minutes, 2);
      expect(c.next!.steps.single.task.id, 'r1');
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
      final c = card('11:52', ticked: {'y1': '11:51'}, plan: plan);
      expect(c.kind, FeastNowKind.ahead);
      expect(c.jobs.single.task.id, 'x');
    });

    test('a ticked job never comes up again, whenever it was due', () {
      final c = card('11:50', ticked: {'r1': '11:40'});
      expect(c.next!.steps.single.id, 'r2');
    });

    test('nothing left is done', () {
      final c = card(
        '13:50',
        ticked: {
          'y1': '11:55',
          'r1': '12:05',
          'r2': '13:05',
          'y2': '13:30',
          'r3': '13:45',
          'g1': '13:40',
        },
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
      final c = card(
        '13:28',
        ticked: {'y1': '11:55', 'r1': '12:05', 'r2': '13:05', 'y2': '13:20'},
        plan: plan,
      );
      expect(c.next!.steps.map((s) => s.id).toSet(), {'r3', 'x'});
      expect(
        feastJobsLine(c.next!.steps),
        'Push the Yorkshires’ centres down, and rest and carve',
      );
    });
  });

  group('timers and prompts', () {
    test('only what was started runs, until it is out', () {
      List<String> running(
        String now, {
        Map<String, String> started = const {},
        Map<String, String> ticked = const {},
      }) => [
        for (final t in feastTimersRunning(
          kitchen(now, started: started, ticked: ticked),
        ))
          t.id,
      ];
      expect(running('13:15'), isEmpty, reason: 'nothing starts by itself');
      expect(running('13:15', started: {'y2': '13:12'}), ['y2']);
      expect(running('13:40', started: {'y2': '13:12'}), ['y2']);
      expect(
        running('13:40', started: {'y2': '13:12'}, ticked: {'y2': '13:33'}),
        isEmpty,
      );
    });

    test('each step prompts as its time comes round, a way out never', () {
      List<String> due(
        String from,
        String to, {
        Map<String, String> started = const {},
      }) => [
        for (final s in feastStepsStarting(
          kitchen(to, ticked: {'r3': '12:00'}, started: started),
          from: at(from),
          to: at(to),
        ))
          s.id,
      ];
      expect(due('11:44', '11:45'), ['y1']);
      expect(due('11:45', '11:59'), isEmpty);
      expect(due('12:00', '13:12'), ['r2', 'g1', 'y2']);
      expect(due('12:00', '13:12', started: {'r2': '12:01'}), ['g1', 'y2']);
      expect(due('13:15', '14:00'), isEmpty, reason: 'r3 is ticked');
    });

    test(
      'whatever cooks or waits by itself rings; work for hands does not',
      () {
        expect(
          [
            for (final t in fx.plan().tasks)
              if (t.rings) t.id,
          ],
          ['r2', 'y2', 'g1'],
        );
      },
    );
  });

  test('one job’s words stand alone', () {
    FeastStep step(FeastTask t) => FeastStep(
      kind: FeastStepKind.hands,
      task: t,
      at: t.start,
      words: t.label,
      does: 'Done',
    );
    final r1 = fx.plan().taskById('r1')!;
    expect(feastJobsLine([step(r1)]), 'Roast in');
    expect(
      feastJobsLine([step(r1), step(r1.copyWith(label: 'OK the oven'))]),
      'Roast in, and OK the oven',
    );
  });
}
