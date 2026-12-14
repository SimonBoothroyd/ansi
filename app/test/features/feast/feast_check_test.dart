import 'dart:convert';

import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart';

void main() {
  List<FeastViolation> check([
    void Function(Map<String, Map<String, Object?>>)? editPlan,
    void Function(Map<String, Object?>)? editSetup,
  ]) => checkFeast(setup(editSetup), plan(editPlan));

  /// The one violation [editPlan] causes, which must be of [rule].
  FeastViolation only(
    FeastRule rule,
    void Function(Map<String, Map<String, Object?>>) editPlan, [
    void Function(Map<String, Object?>)? editSetup,
  ]) {
    final found = check(editPlan, editSetup);
    expect(found.map((v) => v.rule), [
      rule,
    ], reason: found.map((v) => v.message).join('\n'));
    return found.single;
  }

  test('the fixture passes every rule', () {
    expect(check(), isEmpty);
  });

  group('references', () {
    test('two tasks may not share an id', () {
      final found = check((t) => t['g1']!['id'] = 'r1');
      expect(found.map((v) => v.rule), contains(FeastRule.duplicateId));
    });

    test('a task belongs to a dish on the menu', () {
      final v = only(FeastRule.unknownDish, (t) {
        t['g1']!['dish'] = 'trifle';
        t['g2'] = {
          ...t['g1']!,
          'id': 'g2',
          'dish': 'gravy',
          'station': {'hob': 2},
          'sources': <String>[],
        };
      });
      expect(v.message, contains('"trifle"'));
      expect(v.taskIds, ['g1']);
    });

    test('every dish has a task', () {
      final v = only(
        FeastRule.dishWithoutTasks,
        (_) {},
        (s) =>
            (s['dishes']! as List).add({'id': 'sprouts', 'title': 'Sprouts'}),
      );
      expect(v.message, startsWith('Sprouts has no tasks'));
    });

    test('a hands-on task names one of the cooks', () {
      expect(
        only(FeastRule.unknownCook, (t) => t['y1']!.remove('cook')).message,
        contains('names no cook'),
      );
      expect(
        only(FeastRule.unknownCook, (t) => t['y1']!['cook'] = 'mum').message,
        contains('"mum", who is not one of the cooks'),
      );
    });

    test('a passive task needs no cook', () {
      expect(check((t) => t['g1']!.remove('cook')), isEmpty);
    });

    test('a task waits only on tasks in the plan, never on itself', () {
      expect(
        only(
          FeastRule.unknownDependency,
          (t) => t['r3']!['after'] = ['r2', 'r9'],
        ).message,
        contains('"r9", which is not a task'),
      );
      expect(
        only(
          FeastRule.unknownDependency,
          (t) => t['g1']!['after'] = ['g1'],
        ).message,
        contains('waits on itself'),
      );
    });

    test('waits that go round in a circle are named in order', () {
      final found = check((t) {
        t['r1']!['after'] = ['r3'];
      });
      final cycle = found.firstWhere(
        (v) => v.rule == FeastRule.dependencyCycle,
      );
      expect(cycle.taskIds, ['r1', 'r3', 'r2', 'r1']);
      expect(cycle.message, contains('"Roast in" (Vegan roast) →'));
    });

    test('a station is an oven shelf or ring the kitchen has', () {
      expect(
        only(
          FeastRule.unknownStation,
          (t) =>
              t['r2']!['station'] = {'oven': 'aga', 'shelf': 1, 'temp_c': 200},
        ).message,
        contains('oven "aga"'),
      );
      expect(
        only(
          FeastRule.unknownStation,
          (t) =>
              t['r2']!['station'] = {'oven': 'main', 'shelf': 4, 'temp_c': 200},
        ).message,
        contains('shelf 4 of the oven, which has 3'),
      );
      expect(
        only(
          FeastRule.unknownStation,
          (t) => t['g1']!['station'] = {'hob': 5},
        ).message,
        contains('hob ring 5. This kitchen has 4'),
      );
    });
  });

  group('the day and the table', () {
    test('a nudge before midnight is the night before', () {
      final found = checkFeast(
        setup(),
        plan().nudged(-12 * 60 - 1, started: const {}),
      );
      expect(found.map((v) => v.rule), contains(FeastRule.beforeTheDay));
      expect(
        found.firstWhere((v) => v.rule == FeastRule.beforeTheDay).message,
        contains('Everything is cooked on the day'),
      );
    });

    test('everything is done by the serving time', () {
      final v = only(FeastRule.notReadyByServing, (t) {
        t['g1']!['minutes'] = 65;
      });
      expect(
        v.message,
        '"Gravy simmers" (Gravy) runs 13:00–14:05, past '
        'serving at 14:00.',
      );
    });
  });

  group('order and waiting', () {
    test('a task starts after what it waits on has finished', () {
      final v = only(FeastRule.startsTooEarly, (t) {
        t['r3']!['start'] = '13:00';
        t['r3']!['holds_minutes'] = 60;
      });
      expect(
        v.message,
        '"Rest and carve" (Vegan roast) starts at 13:00, but "Roast cooks" '
        '(Vegan roast) only finishes at 13:05.',
      );
      expect(v.taskIds, ['r2', 'r3']);
    });

    test('a result waits no longer than it holds for what follows', () {
      final v = only(FeastRule.waitsTooLong, (t) {
        t['r2']!['holds_minutes'] = 10;
      });
      expect(v.message, contains('waits 25 min for "Rest and carve"'));
      expect(v.message, endsWith('It holds 10.'));
    });

    test('nor for the table, when nothing follows it', () {
      final v = only(FeastRule.waitsTooLong, (t) {
        t['y2']!['holds_minutes'] = 0;
      });
      expect(
        v.message,
        '"Yorkshires bake" (Yorkshires) is done at 13:30 and waits 30 min '
        'for the table at 14:00. It holds 0.',
      );
    });
  });

  group("a recipe's holds", () {
    /// The setup with these breakdown holds, by breakdown task id.
    void Function(Map<String, Object?>) holds(
      Map<String, Map<String, Object?>> byId,
    ) =>
        (s) => s['holds'] = byId;

    test('a plan may not lengthen the hold its recipe gives', () {
      final found = check(
        null,
        holds({
          'r2': {'holds_minutes': 10},
        }),
      );
      expect(found.map((v) => v.rule), [
        FeastRule.holdLoosened,
        FeastRule.waitsTooLong,
      ]);
      expect(
        found.first.message,
        '"Roast cooks" (Vegan roast) holds 30 min in the plan, but its '
        'recipe gives it 10 min. A plan may shorten a hold, never lengthen '
        'it.',
      );
      expect(found.first.taskIds, ['r2']);
      // The wait is held to the recipe's 10, not the plan's 30.
      expect(found.last.message, contains('waits 25 min'));
      expect(found.last.message, endsWith('It holds 10.'));
    });

    test('nor clear it where the recipe gives a number', () {
      final found = check(
        (t) => t['r2']!.remove('holds_minutes'),
        holds({
          'r2': {'holds_minutes': 10},
        }),
      );
      expect(found.map((v) => v.rule), [
        FeastRule.holdLoosened,
        FeastRule.waitsTooLong,
      ]);
      expect(
        found.first.message,
        startsWith(
          '"Roast cooks" (Vegan roast) waits as long as it likes in the '
          'plan, but its recipe gives it 10 min.',
        ),
      );
    });

    test('a plan may shorten a hold, and is held to its own', () {
      final roomy = holds({
        'r2': {'holds_minutes': 60},
      });
      expect(check(null, roomy), isEmpty);
      final v = only(
        FeastRule.waitsTooLong,
        (t) => t['r2']!['holds_minutes'] = 10,
        roomy,
      );
      expect(v.message, endsWith('It holds 10.'));
    });

    test('a recipe hold of null sets no limit', () {
      expect(
        check(
          (t) => t['r2']!['holds_minutes'] = 600,
          holds({
            'r2': {'holds_minutes': null},
          }),
        ),
        isEmpty,
      );
    });

    test('a task with an id of its own is held to the loosest recipe task '
        'it covers', () {
      // The gravy simmers until 13:40 and waits 20 min for the table.
      final twoJobs = holds({
        'gravy-1': {
          'holds_minutes': 5,
          'sources': ['line:g1'],
        },
        'gravy-2': {
          'holds_minutes': 10,
          'sources': ['line:g1'],
        },
        // Cites work the plan's task does not, so it is not one it covers.
        'gravy-3': {
          'holds_minutes': 0,
          'sources': ['line:g1', 'step:g9'],
        },
      });
      final found = check(null, twoJobs);
      expect(found.map((v) => v.rule), [
        FeastRule.holdLoosened,
        FeastRule.waitsTooLong,
      ]);
      expect(
        found.first.message,
        startsWith(
          '"Gravy simmers" (Gravy) waits as long as it likes in the plan, '
          'but the recipe tasks it covers hold at most 10 min.',
        ),
      );
      expect(found.last.message, endsWith('It holds 10.'));
      // One of them waits as long as it likes, so the merge may too.
      expect(
        check(
          null,
          holds({
            'gravy-1': {
              'holds_minutes': 5,
              'sources': ['line:g1'],
            },
            'gravy-2': {
              'holds_minutes': null,
              'sources': ['line:g1'],
            },
          }),
        ),
        isEmpty,
      );
    });

    test('a setup without them goes by the plan, as before', () {
      expect(check((t) => t['r2']!['holds_minutes'] = 600), isEmpty);
    });
  });

  group('dry prep first', () {
    test('dry prep done when the heat goes on passes', () {
      // The batter ends at 11:55 and "Roast in" at 12:05, as the roast goes
      // on: done by the heat is done in time.
      expect(check((t) => t['y1']!['start'] = '11:55'), isEmpty);
    });

    test('dry prep still running once the heat is on fails', () {
      final v = only(
        FeastRule.dryPrepAfterHeat,
        (t) => t['y1']!['start'] = '12:30',
      );
      expect(
        v.message,
        '"Whisk the batter" (Yorkshires) runs 12:30–12:40, but "Roast cooks" '
        '(Vegan roast) puts the heat on at 12:05, and all dry prep is done '
        'before the heat goes on.',
      );
      expect(v.taskIds, ['r2', 'y1']);
    });

    test('the first heat may be the hob, and every dry task after it is '
        'named', () {
      final found = check((t) => t['g1']!['start'] = '11:30');
      expect(found.map((v) => (v.rule, v.taskIds.join(','))), [
        (FeastRule.dryPrepAfterHeat, 'r1,g1'),
        (FeastRule.dryPrepAfterHeat, 'y1,g1'),
      ]);
      expect(
        found.last.message,
        '"Whisk the batter" (Yorkshires) runs 11:45–11:55, but "Gravy '
        'simmers" (Gravy) puts the heat on at 11:30, and all dry prep is '
        'done before the heat goes on.',
      );
    });

    test('hands-on work that waits on something heated is not dry', () {
      // Plating waits on the carving, which waits on the roast: it comes
      // when the heat has done its work.
      expect(
        check((t) {
          t['r4'] = {
            'id': 'r4',
            'dish': 'roast',
            'label': 'Plate the roast',
            'kind': 'hands',
            'start': '13:45',
            'minutes': 5,
            'cook': 'simon',
            'after': ['r3'],
          };
        }),
        isEmpty,
      );
    });

    test('nor is work that waits on something resting', () {
      // A chilled salad is seeded just before serving: it waits on the
      // chilling, not on the heat.
      void salad(Map<String, Map<String, Object?>> t) {
        t['c1'] = {
          'id': 'c1',
          'dish': 'roast',
          'label': 'Slice the cucumber',
          'kind': 'hands',
          'start': '11:40',
          'minutes': 5,
          'cook': 'simon',
        };
        t['c2'] = {
          'id': 'c2',
          'dish': 'roast',
          'label': 'Chill the cucumber',
          'kind': 'passive',
          'start': '11:45',
          'minutes': 60,
          'after': ['c1'],
        };
        t['c3'] = {
          'id': 'c3',
          'dish': 'roast',
          'label': 'Seed the cucumber',
          'kind': 'hands',
          'start': '13:55',
          'minutes': 1,
          'cook': 'ana',
          'after': ['c2'],
        };
      }

      expect(check(salad), isEmpty);
      // The slicing is dry prep all the same.
      final v = only(FeastRule.dryPrepAfterHeat, (t) {
        salad(t);
        t['c1']!['start'] = '12:10';
        t['c2']!['start'] = '12:15';
      });
      expect(
        v.message,
        startsWith(
          '"Slice the cucumber" (Vegan roast) runs '
          '12:10–12:15',
        ),
      );
    });

    test('a preheat is not heat: dry prep may run while the oven warms', () {
      // The oven warms from 11:30 with nothing in it and waits on nothing.
      void preheat(Map<String, Map<String, Object?>> t) {
        t['p1'] = {
          'id': 'p1',
          'dish': 'roast',
          'label': 'Heat the oven to 200°C',
          'kind': 'passive',
          'start': '11:30',
          'minutes': 15,
          'station': {'oven': 'main', 'shelf': 2, 'temp_c': 200},
        };
        t['r2']!['after'] = ['r1', 'p1'];
      }

      expect(check(preheat), isEmpty);
      // An oven task that waits on something has food in it: it is heat.
      final v = only(FeastRule.dryPrepAfterHeat, (t) {
        preheat(t);
        t['p1']!['after'] = ['y1'];
        t['y1']!['start'] = '11:15';
        t['p1']!['label'] = 'Heat the oil';
        t['r1']!['start'] = '11:45';
        t['r1']!['minutes'] = 20;
      });
      expect(
        v.message,
        startsWith('"Roast in" (Vegan roast) runs 11:45–12:05'),
      );
      expect(
        v.message,
        contains('"Heat the oil" (Vegan roast) puts the heat on at 11:30'),
      );
    });
  });

  group('the kitchen and the hands', () {
    test('an oven has one temperature at a time', () {
      final v = only(FeastRule.ovenTwoTemperatures, (t) {
        t['y2']!['start'] = '12:50';
        t['y2']!['station'] = {'oven': 'main', 'shelf': 2, 'temp_c': 220};
        t['y2']!['holds_minutes'] = 70;
      });
      expect(
        v.message,
        'The oven is at 200°C for "Roast cooks" (Vegan roast) and 220°C for '
        '"Yorkshires bake" (Yorkshires) at 12:50. An oven has one '
        'temperature.',
      );
    });

    test('two dishes may share the oven at one temperature', () {
      expect(
        check((t) {
          t['y2']!['start'] = '12:50';
          t['y2']!['station'] = {'oven': 'main', 'shelf': 2, 'temp_c': 200};
          t['y2']!['holds_minutes'] = 70;
        }),
        isEmpty,
      );
    });

    test('one shelf holds one thing at a time', () {
      final v = only(FeastRule.stationDoubleBooked, (t) {
        t['y2']!['start'] = '12:50';
        t['y2']!['station'] = {'oven': 'main', 'shelf': 1, 'temp_c': 200};
        t['y2']!['holds_minutes'] = 70;
      });
      expect(v.message, contains('both need shelf 1 of the oven at 12:50'));
    });

    test('one ring holds one pan at a time', () {
      final v = only(FeastRule.stationDoubleBooked, (t) {
        t['g2'] = {
          ...t['g1']!,
          'id': 'g2',
          'label': 'Sprouts boil',
          'start': '13:30',
          'minutes': 8,
          'sources': <String>[],
        };
      });
      expect(v.message, contains('both need hob ring 1 at 13:30'));
    });

    test('a cook has one pair of hands', () {
      final v = only(FeastRule.cookDoubleBooked, (t) {
        t['r1']!['cook'] = 'ana';
        t['r1']!['start'] = '11:50';
      });
      expect(
        v.message,
        'Ana has "Roast in" (Vegan roast) and "Whisk the batter" '
        '(Yorkshires) at once, from 11:50.',
      );
    });

    test('back-to-back is not at once', () {
      expect(
        check((t) {
          t['r1']!['cook'] = 'ana';
          t['r1']!['start'] = '11:55';
        }),
        isEmpty,
      );
    });

    test('a passive task leaves the cook free', () {
      expect(check((t) => t['r2']!['cook'] = 'simon'), isEmpty);
    });
  });

  group("the recipes' work", () {
    test('every required source is covered by some task', () {
      final v = only(FeastRule.notCovered, (t) => t['g1']!.remove('sources'));
      expect(v.message, startsWith('No task covers line:g1'));
    });

    /// The Yorkshires' bake, [minutes] long, still ending at 13:30.
    void bakeFor(Map<String, Map<String, Object?>> t, int minutes) {
      t['y2']!['start'] = formatClock(13 * 60 + 30 - minutes);
      t['y2']!['minutes'] = minutes;
    }

    test('a timer given its low end is kept', () {
      expect(check((t) => bakeFor(t, 20)), isEmpty);
    });

    test('a timer is never cut short', () {
      final v = only(FeastRule.timerCutShort, (t) => bakeFor(t, 3));
      expect(
        v.message,
        '"Yorkshires bake" (Yorkshires) runs 3 min, but the recipe gives '
        'timer:y1 at least 20 min.',
      );
      expect(v.taskIds, ['y2']);
    });

    test('a setup without timers has no lengths to hold it to', () {
      expect(check((t) => bakeFor(t, 3), (s) => s.remove('timers')), isEmpty);
    });

    /// The bake split in two: [first] from 13:10, [second] ending at 13:30.
    void splitBake(Map<String, Map<String, Object?>> t, int first, int second) {
      t['y2']!['minutes'] = first;
      t['y3'] = {
        ...t['y2']!,
        'id': 'y3',
        'label': 'Yorkshires finish',
        'start': formatClock(13 * 60 + 30 - second),
        'minutes': second,
        'after': ['y2'],
      };
    }

    test('two tasks covering one timer count the minutes either runs', () {
      expect(check((t) => splitBake(t, 10, 10)), isEmpty);

      final gap = only(FeastRule.timerCutShort, (t) => splitBake(t, 5, 5));
      expect(
        gap.message,
        '"Yorkshires bake" and "Yorkshires finish" (Yorkshires) run timer:y1 '
        'for 10 min between them, but the recipe gives it at least 20 min.',
      );
      expect(gap.taskIds, ['y2', 'y3']);

      final empty = only(FeastRule.timerCutShort, (t) => splitBake(t, 0, 0));
      expect(empty.message, contains('for 0 min between them'));
    });
  });

  test('violations come in rule order, then plan order', () {
    final found = check((t) {
      t['g1']!['minutes'] = 65;
      t['r3']!['cook'] = 'mum';
      t['y1']!['cook'] = 'mum';
    });
    expect(found.map((v) => (v.rule, v.taskIds.join(','))), [
      (FeastRule.unknownCook, 'r3'),
      (FeastRule.unknownCook, 'y1'),
      (FeastRule.notReadyByServing, 'g1'),
    ]);
  });

  group('feastCheckReport', () {
    test('a passing plan is ok, exit 0', () {
      expect(feastCheckReport(input()), (exitCode: 0, output: 'ok'));
    });

    test('a failing plan prints one rule per line, exit 1', () {
      final tasks = taskJson();
      tasks['g1']!['minutes'] = 65;
      tasks['y1']!['cook'] = 'mum';
      final report = feastCheckReport(
        input(planOverride: {'tasks': tasks.values.toList()}),
      );
      expect(report.exitCode, 1);
      expect(report.output.split('\n'), hasLength(2));
    });

    test('as JSON, the rule, the sentence and the tasks', () {
      final tasks = taskJson();
      tasks['y1']!['cook'] = 'mum';
      final report = feastCheckReport(
        input(planOverride: {'tasks': tasks.values.toList()}),
        asJson: true,
      );
      expect(jsonDecode(report.output), [
        {
          'rule': 'unknownCook',
          'message':
              '"Whisk the batter" (Yorkshires) is given to "mum", who is not '
              'one of the cooks.',
          'tasks': ['y1'],
        },
      ]);
    });

    test("reads the setup's timers", () {
      final tasks = taskJson();
      tasks['y2']!['start'] = '13:27';
      tasks['y2']!['minutes'] = 3;
      final report = feastCheckReport(
        input(planOverride: {'tasks': tasks.values.toList()}),
      );
      expect(report.exitCode, 1);
      expect(report.output, contains('at least 20 min'));
    });

    test('input that is not a setup and a plan is exit 2, naming the path', () {
      expect(feastCheckReport('[]').exitCode, 2);
      final report = feastCheckReport(input(planOverride: {'tasks': 'none'}));
      expect(report, (
        exitCode: 2,
        output: 'invalid: plan.tasks: expected a list',
      ));
    });
  });
}
