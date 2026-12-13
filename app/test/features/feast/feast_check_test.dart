import 'dart:convert';

import 'package:ansi/features/feast/domain/feast_check.dart';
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
        t['y1']!['cook'] = 'simon';
        t['y1']!['start'] = '12:02';
      });
      expect(
        v.message,
        'Simon has "Roast in" (Vegan roast) and "Whisk the batter" '
        '(Yorkshires) at once, from 12:02.',
      );
    });

    test('back-to-back is not at once', () {
      expect(
        check((t) {
          t['y1']!['cook'] = 'simon';
          t['y1']!['start'] = '12:05';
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
