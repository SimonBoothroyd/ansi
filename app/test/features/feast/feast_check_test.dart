import 'dart:convert';

import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart';

void main() {
  List<FeastViolation> check([
    void Function(Map<String, Map<String, Object?>>)? editPlan,
    void Function(Map<String, Object?>)? editSetup,
  ]) => checkFeast(setup(editSetup), tablePlan(editPlan));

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
          'sources': ['step:g2'],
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

    test('no task names a cook, and a stray one is ignored', () {
      expect(check((t) => t['y1']!['cook'] = 'mum'), isEmpty);
      expect(tablePlan().tasks.first.toJson().containsKey('cook'), isFalse);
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
        tablePlan().nudged(-12 * 60 - 1, started: const {}),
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
        '(Vegan roast) only finishes at 13:40.',
      );
      expect(v.taskIds, ['r2', 'r3']);
    });

    test('a result waits no longer than it holds for what follows', () {
      final v = only(FeastRule.waitsTooLong, (t) {
        t['y1']!['holds_minutes'] = 10;
      });
      expect(v.message, contains('waits 105 min for "Yorkshires bake"'));
      expect(v.message, endsWith('It holds 10.'));
    });

    test('nor for the table, when nothing follows it', () {
      // Done early, it is also off the heat before the table.
      final found = check((t) {
        t['g1']!['minutes'] = 40;
        t['g1']!['holds_minutes'] = 0;
      });
      expect(found.map((v) => v.rule), [
        FeastRule.waitsTooLong,
        FeastRule.offHeatTooLong,
      ]);
      expect(
        found.first.message,
        '"Gravy simmers" (Gravy) is done at 13:40 and waits 20 min for the '
        'table at 14:00. It holds 0.',
      );
    });
  });

  group("a recipe's holds", () {
    /// The setup with these breakdown holds, by breakdown task id.
    void Function(Map<String, Object?>) holds(
      Map<String, Map<String, Object?>> byId,
    ) =>
        (s) => s['holds'] = byId;

    // The batter is whisked at 11:45 and waits 105 min for its bake.
    test('a plan may not lengthen the hold its recipe gives', () {
      final found = check(
        (t) => t['y1']!['holds_minutes'] = 120,
        holds({
          'y1': {'holds_minutes': 10},
        }),
      );
      expect(found.map((v) => v.rule), [
        FeastRule.holdLoosened,
        FeastRule.waitsTooLong,
      ]);
      expect(
        found.first.message,
        '"Whisk the batter" (Yorkshires) holds 120 min in the plan, but its '
        'recipe gives it 10 min. A plan may shorten a hold, never lengthen '
        'it.',
      );
      expect(found.first.taskIds, ['y1']);
      // The wait is held to the recipe's 10, not the plan's 120.
      expect(found.last.message, contains('waits 105 min'));
      expect(found.last.message, endsWith('It holds 10.'));
    });

    test('nor clear it where the recipe gives a number', () {
      final found = check(
        null,
        holds({
          'y1': {'holds_minutes': 10},
        }),
      );
      expect(found.map((v) => v.rule), [
        FeastRule.holdLoosened,
        FeastRule.waitsTooLong,
      ]);
      expect(
        found.first.message,
        startsWith(
          '"Whisk the batter" (Yorkshires) waits as long as it likes in the '
          'plan, but its recipe gives it 10 min.',
        ),
      );
    });

    test('a plan may shorten a hold, and is held to its own', () {
      final roomy = holds({
        'y1': {'holds_minutes': 600},
      });
      expect(check((t) => t['y1']!['holds_minutes'] = 120, roomy), isEmpty);
      final v = only(
        FeastRule.waitsTooLong,
        (t) => t['y1']!['holds_minutes'] = 10,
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
      // Cut short, the gravy simmers until 13:40 and waits 20 min for the
      // table.
      void early(Map<String, Map<String, Object?>> t) =>
          t['g1']!['minutes'] = 40;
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
      final found = check(early, twoJobs);
      expect(found.map((v) => v.rule), [
        FeastRule.holdLoosened,
        FeastRule.waitsTooLong,
        FeastRule.offHeatTooLong,
      ]);
      expect(
        found.first.message,
        startsWith(
          '"Gravy simmers" (Gravy) waits as long as it likes in the plan, '
          'but the recipe tasks it covers hold at most 10 min.',
        ),
      );
      expect(found[1].message, endsWith('It holds 10.'));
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
    // Dry prep gets ingredients ready (chopping, peeling, weighing); making
    // a component (a batter, a mix) is not prep. The fixture has none, so
    // each test adds its own.

    /// Counts [refs] as recipe work, and gives the setup the breakdown
    /// tasks' [marks] (id → prep), each citing what [cites] says.
    void Function(Map<String, Object?>) work(
      List<String> refs, [
      Map<String, bool> marks = const {},
      Map<String, List<String>> cites = const {},
    ]) => (s) {
      (s['required_sources']! as List).addAll(refs);
      if (marks.isNotEmpty) {
        s['holds'] = {
          for (final MapEntry(:key, :value) in marks.entries)
            key: {
              'holds_minutes': null,
              'sources': cites[key] ?? const <String>[],
              'prep': value,
            },
        };
      }
    };

    Map<String, Object?> task(
      String id,
      String label, {
      required String start,
      int minutes = 10,
      String dish = 'gravy',
      List<String>? sources,
      List<String> after = const [],
    }) => {
      'id': id,
      'dish': dish,
      'label': label,
      'kind': 'hands',
      'start': start,
      'minutes': minutes,
      'sources': sources ?? ['step:$id'],
      'after': after,
    };

    /// Chop the onion, a line note, from [start].
    void Function(Map<String, Map<String, Object?>>) onion(String start) =>
        (t) => t['o1'] = task(
          'o1',
          'Chop 1 onion',
          start: start,
          sources: ['line:o1'],
        );

    test('a line note done when the heat goes on passes', () {
      // The onion ends at 12:05, as the roast goes on: done by the heat is
      // done in time.
      expect(check(onion('11:30'), work(['line:o1'])), isEmpty);
      expect(check(onion('11:55'), work(['line:o1'])), isEmpty);
    });

    test('a line note still going once the heat is on fails, whatever its '
        'breakdown says', () {
      for (final marks in [
        const <String, bool>{},
        const {'o1': false},
      ]) {
        final v = only(
          FeastRule.dryPrepAfterHeat,
          onion('12:10'),
          work(
            ['line:o1'],
            marks,
            {
              'o1': ['line:o1'],
            },
          ),
        );
        expect(
          v.message,
          '"Chop 1 onion" (Gravy) runs 12:10–12:20, but "Roast cooks" '
          '(Vegan roast) puts the heat on at 12:05, and all dry prep is done '
          'before the heat goes on.',
        );
        expect(v.taskIds, ['r2', 'o1']);
      }
    });

    test('a task its breakdown marks as prep is held, by its id or its '
        'refs', () {
      void lemons(Map<String, Map<String, Object?>> t, String id) =>
          t[id] = task(
            id,
            'Slice 2 lemons',
            dish: 'roast',
            start: '12:10',
            minutes: 5,
            sources: ['step:r9'],
          );
      final marked = work(['step:r9'], {'r9': true}, {
        'r9': ['step:r9'],
      });
      final kept = only(
        FeastRule.dryPrepAfterHeat,
        (t) => lemons(t, 'r9'),
        marked,
      );
      expect(kept.taskIds, ['r2', 'r9']);
      // Renamed, it still cites every ref of the prep it covers.
      only(FeastRule.dryPrepAfterHeat, (t) => lemons(t, 'lemons'), marked);
      // Unmarked, it is not prep: an old breakdown read before the mark.
      expect(check((t) => lemons(t, 'r9'), work(['step:r9'])), isEmpty);
    });

    test('a batter made once the heat is on passes', () {
      void late(Map<String, Map<String, Object?>> t) =>
          t['y1']!['start'] = '12:30';
      expect(check(late), isEmpty);
      expect(check(late, work([], {'y1': false})), isEmpty);
    });

    test('a merged task is prep only when all it covers is', () {
      void merged(Map<String, Map<String, Object?>> t) => t['m1'] = task(
        'm1',
        'Weigh the flour, make the stuffing mix',
        dish: 'roast',
        start: '12:10',
        sources: ['step:r8', 'step:r9'],
      );
      final cites = {
        'a': ['step:r8'],
        'b': ['step:r9'],
      };
      expect(
        check(
          merged,
          work(['step:r8', 'step:r9'], {'a': true, 'b': false}, cites),
        ),
        isEmpty,
      );
      only(
        FeastRule.dryPrepAfterHeat,
        merged,
        work(['step:r8', 'step:r9'], {'a': true, 'b': true}, cites),
      );
    });

    test('the first heat may be the hob, and every prep task after it is '
        'named', () {
      final found = check((t) {
        t['g1']!['start'] = '11:30';
        t['g1']!['minutes'] = 150;
        onion('11:30')(t);
        t['o2'] = task(
          'o2',
          'Peel 2 carrots',
          start: '11:40',
          sources: ['line:o2'],
        );
      }, work(['line:o1', 'line:o2']));
      expect(found.map((v) => (v.rule, v.taskIds.join(','))), [
        (FeastRule.dryPrepAfterHeat, 'g1,o1'),
        (FeastRule.dryPrepAfterHeat, 'g1,o2'),
      ]);
      expect(
        found.last.message,
        '"Peel 2 carrots" (Gravy) runs 11:40–11:50, but "Gravy simmers" '
        '(Gravy) puts the heat on at 11:30, and all dry prep is done before '
        'the heat goes on.',
      );
    });

    test('prep that waits on something heated comes when that is ready', () {
      // Slicing waits on the carving, which waits on the roast.
      expect(
        check((t) {
          t['r3']!['minutes'] = 10;
          t['r4'] = task(
            'r4',
            'Slice the roast',
            dish: 'roast',
            start: '13:50',
            after: ['r3'],
          );
        }, work([], {'r4': true})),
        isEmpty,
      );
    });

    test('nor does prep that waits on something chilling', () {
      // A chilled salad is seeded just before serving: it waits on the
      // chilling, not on the heat.
      void salad(Map<String, Map<String, Object?>> t) {
        t['c1'] = task(
          'c1',
          'Slice the cucumber',
          dish: 'roast',
          start: '11:40',
          minutes: 5,
          sources: ['line:c1'],
        );
        t['c2'] = {
          'id': 'c2',
          'dish': 'roast',
          'label': 'Chill the cucumber',
          'kind': 'passive',
          'start': '11:45',
          'minutes': 60,
          'after': ['c1'],
          'sources': ['step:c2'],
        };
        t['c3'] = task(
          'c3',
          'Seed the cucumber',
          dish: 'roast',
          start: '13:55',
          minutes: 1,
          sources: ['line:c3'],
          after: ['c2'],
        );
      }

      final lines = work(['line:c1', 'line:c3']);
      expect(check(salad, lines), isEmpty);
      // The slicing is dry prep all the same.
      final v = only(FeastRule.dryPrepAfterHeat, (t) {
        salad(t);
        t['c1']!['start'] = '12:10';
        t['c2']!['start'] = '12:15';
      }, lines);
      expect(
        v.message,
        startsWith('"Slice the cucumber" (Vegan roast) runs 12:10–12:15'),
      );
    });

    test('nor does prep that waits on a component being made', () {
      // Weighing the mix into tins waits on the mix, which comes when the
      // roast wants it.
      expect(
        check((t) {
          t['m1'] = task(
            'm1',
            'Make the nut roast mix',
            dish: 'roast',
            start: '12:10',
          );
          t['m2'] = task(
            'm2',
            'Weigh the mix into two tins',
            dish: 'roast',
            start: '12:20',
            minutes: 5,
            after: ['m1'],
          );
        }, work([], {'m1': false, 'm2': true})),
        isEmpty,
      );
    });

    test('a preheat is not heat: prep may run while the oven warms', () {
      // The oven warms from 11:30 with nothing in it: it waits on nothing,
      // has no timer and covers no line.
      void preheat(Map<String, Map<String, Object?>> t) {
        t['p1'] = {
          'id': 'p1',
          'dish': 'roast',
          'label': 'Heat the oven to 200°C',
          'kind': 'passive',
          'start': '11:30',
          'minutes': 15,
          'station': {'oven': 'main', 'shelf': 2, 'temp_c': 200},
          'sources': ['step:p1'],
        };
        t['r2']!['after'] = ['r1', 'p1'];
        onion('11:30')(t);
      }

      final line = work(['line:o1']);
      expect(check(preheat, line), isEmpty);
      // An oven task that waits on something has food in it: it is heat.
      final v = only(FeastRule.dryPrepAfterHeat, (t) {
        preheat(t);
        t['p1']!['after'] = ['y1'];
        t['p1']!['label'] = 'Heat the oil';
        t['y1']!['start'] = '11:15';
      }, line);
      expect(v.message, startsWith('"Chop 1 onion" (Gravy) runs 11:30–11:40'));
      expect(
        v.message,
        contains('"Heat the oil" (Vegan roast) puts the heat on at 11:30'),
      );
    });

    test('an oven job on a timer is cooking, though it waits on nothing', () {
      // A dish that goes straight in is not an empty oven warming.
      final v = only(FeastRule.dryPrepAfterHeat, (t) {
        t['p1'] = {
          'id': 'p1',
          'dish': 'roast',
          'label': 'Roast the nut roast',
          'kind': 'passive',
          'start': '11:30',
          'minutes': 15,
          'station': {'oven': 'main', 'shelf': 2, 'temp_c': 200},
          'sources': ['step:p1'],
          'timer': {'low_seconds': 900, 'high_seconds': 900},
        };
        onion('11:30')(t);
      }, work(['line:o1']));
      expect(
        v.message,
        contains(
          '"Roast the nut roast" (Vegan roast) puts the heat on at '
          '11:30',
        ),
      );
    });

    test('so is one that covers a recipe line', () {
      final v = only(FeastRule.dryPrepAfterHeat, (t) {
        t['p1'] = {
          'id': 'p1',
          'dish': 'roast',
          'label': 'Toast the almonds',
          'kind': 'passive',
          'start': '11:30',
          'minutes': 10,
          'station': {'oven': 'main', 'shelf': 2, 'temp_c': 180},
          'sources': ['line:a1'],
        };
        onion('11:30')(t);
      }, work(['line:o1', 'line:a1']));
      expect(
        v.message,
        contains(
          '"Toast the almonds" (Vegan roast) puts the heat on at '
          '11:30',
        ),
      );
    });
  });

  group('the kitchen and the hands', () {
    test('an oven has one temperature at a time', () {
      final v = only(FeastRule.ovenTwoTemperatures, (t) {
        t['y2']!['start'] = '13:30';
        t['y2']!['minutes'] = 30;
        t['y2']!['station'] = {'oven': 'main', 'shelf': 2, 'temp_c': 220};
      });
      expect(
        v.message,
        'The oven is at 200°C for "Roast cooks" (Vegan roast) and 220°C for '
        '"Yorkshires bake" (Yorkshires) at 13:30. An oven has one '
        'temperature.',
      );
    });

    test('two dishes may share the oven at one temperature', () {
      expect(
        check((t) {
          t['y2']!['start'] = '13:30';
          t['y2']!['minutes'] = 30;
          t['y2']!['station'] = {'oven': 'main', 'shelf': 2, 'temp_c': 200};
        }),
        isEmpty,
      );
    });

    test('one shelf holds one thing at a time', () {
      final v = only(FeastRule.stationDoubleBooked, (t) {
        t['y2']!['start'] = '13:30';
        t['y2']!['minutes'] = 30;
        t['y2']!['station'] = {'oven': 'main', 'shelf': 1, 'temp_c': 200};
      });
      expect(v.message, contains('both need shelf 1 of the oven at 13:30'));
    });

    test('one ring holds one pan at a time', () {
      final v = only(FeastRule.stationDoubleBooked, (t) {
        t['g2'] = {
          ...t['g1']!,
          'id': 'g2',
          'label': 'Sprouts boil',
          'start': '13:30',
          'minutes': 8,
          'sources': ['step:g2'],
        };
      });
      expect(v.message, contains('both need hob ring 1 at 13:30'));
    });

    test('as many hands-on jobs at once as there are cooks', () {
      // Two cooks: the roast goes in while the batter is whisked.
      expect(check((t) => t['r1']!['start'] = '11:50'), isEmpty);
    });

    test('never more hands-on jobs at once than cooks', () {
      final v = only(
        FeastRule.tooManyHands,
        (t) => t['r1']!['start'] = '11:50',
        (s) => s['cooks'] = 1,
      );
      expect(
        v.message,
        '"Roast in" (Vegan roast) and "Whisk the batter" (Yorkshires) both '
        'need hands at 11:50, but there is 1 cook.',
      );
      expect(v.taskIds, ['r1', 'y1']);
    });

    test('three at once with two cooks names all three', () {
      final v = only(FeastRule.tooManyHands, (t) {
        t['r1']!['start'] = '11:50';
        t['g2'] = {
          'id': 'g2',
          'dish': 'gravy',
          'label': 'Whisk the gravy',
          'kind': 'hands',
          'start': '11:45',
          'minutes': 10,
          'sources': ['line:g1'],
        };
      });
      expect(
        v.message,
        '"Roast in" (Vegan roast), "Whisk the batter" (Yorkshires) and '
        '"Whisk the gravy" (Gravy) all need hands at 11:50, but there are 2 '
        'cooks.',
      );
    });

    test('back-to-back is not at once', () {
      expect(
        check((t) => t['r1']!['start'] = '11:55', (s) => s['cooks'] = 1),
        isEmpty,
      );
    });

    test('a passive task takes no hands', () {
      expect(
        check((t) => t['r2']!['kind'] = 'passive', (s) => s['cooks'] = 1),
        isEmpty,
      );
    });
  });

  group("the recipes' work", () {
    test('every task cites the recipe work it comes from', () {
      for (final edit in <void Function(Map<String, Object?>)>[
        (t) => t.remove('sources'),
        (t) => t['sources'] = <String>[],
      ]) {
        final v = only(FeastRule.taskUnsourced, (t) => edit(t['y1']!));
        expect(
          v.message,
          '"Whisk the batter" (Yorkshires) cites no recipe work: give it the '
          'step, timer or line it comes from.',
        );
        expect(v.taskIds, ['y1']);
      }
    });

    test('every required source is covered by some task', () {
      final v = only(
        FeastRule.notCovered,
        (t) => t['g1']!['sources'] = ['step:g2'],
      );
      expect(v.message, startsWith('No task covers line:g1'));
    });

    /// The Yorkshires' bake, [minutes] long, still ending at 14:00.
    void bakeFor(Map<String, Map<String, Object?>> t, int minutes) {
      t['y2']!['start'] = formatClock(14 * 60 - minutes);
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

    /// The bake split in two: [first] from 13:40, [second] ending at 14:00.
    void splitBake(Map<String, Map<String, Object?>> t, int first, int second) {
      t['y2']!['minutes'] = first;
      t['y3'] = {
        ...t['y2']!,
        'id': 'y3',
        'label': 'Yorkshires finish',
        'start': formatClock(14 * 60 - second),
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

    /// The setup's holds, as the Yorkshires' breakdown gives its bake: at
    /// [tempC] by the recipe, or with no oven figure when null.
    void Function(Map<String, Object?>) recipeAt(int? tempC) =>
        (s) => s['holds'] = {
          'y2': {
            'holds_minutes': 30,
            'sources': ['timer:y1'],
            if (tempC != null) 'temp_c': tempC,
          },
        };

    void setAt(Map<String, Map<String, Object?>> t, String id, int temp) =>
        t[id]!['station'] = {...t[id]!['station']! as Map, 'temp_c': temp};

    test('a dish moved off its recipe figure runs as long as the cook says, '
        'shorter or longer', () {
      // Hotter than the recipe's 220°, for less than its 20 minutes.
      expect(
        check((t) {
          bakeFor(t, 12);
          setAt(t, 'y2', 240);
        }, recipeAt(220)),
        isEmpty,
      );
      // A part of the bake moved is enough: its time is the cook's.
      expect(
        check((t) {
          splitBake(t, 5, 5);
          setAt(t, 'y3', 240);
        }, recipeAt(220)),
        isEmpty,
      );
    });

    test('at the recipe figure, or with no figure to compare, the timer’s '
        'low end still holds', () {
      final own = only(
        FeastRule.timerCutShort,
        (t) => bakeFor(t, 12),
        recipeAt(220),
      );
      expect(own.taskIds, ['y2']);
      // A setup from before the figures knows no dish is moved.
      only(FeastRule.timerCutShort, (t) {
        bakeFor(t, 12);
        setAt(t, 'y2', 240);
      }, recipeAt(null));
    });
  });

  group('every hot dish off the heat at the table', () {
    test('a dish done early fails, saying when', () {
      final v = only(FeastRule.offHeatTooLong, (t) => t['g1']!['minutes'] = 40);
      expect(
        v.message,
        '"Gravy simmers" (Gravy) comes off the heat at 13:40, 20 min before '
        'serving at 14:00. Every hot dish comes off the heat at serving, '
        'after only its own rest and finishing.',
      );
      expect(v.taskIds, ['g1']);
    });

    test('its own finishing counts: hands-on work, or a recipe timer', () {
      // The roast is out at 13:40 and carved until 14:00: the fixture passes.
      void rest(Map<String, Map<String, Object?>> t) =>
          t['r3']!['kind'] = 'passive';
      final waiting = only(FeastRule.offHeatTooLong, rest);
      expect(waiting.message, contains('comes off the heat at 13:40, 20 min'));
      expect(
        check((t) {
          rest(t);
          t['r3']!['timer'] = {'low_seconds': 1200, 'high_seconds': 1200};
        }),
        isEmpty,
      );
    });

    test('a gap before the finishing is a wait', () {
      final v = only(FeastRule.offHeatTooLong, (t) {
        t['r3']!['start'] = '13:45';
        t['r3']!['minutes'] = 15;
      });
      expect(
        v.message,
        '"Roast cooks" (Vegan roast) comes off the heat at 13:40, 20 min '
        'before serving at 14:00, and what follows it in the dish takes 15 '
        'min. Every hot dish comes off the heat at serving, after only its '
        'own rest and finishing.',
      );
    });

    test('a dish with nothing on the heat is not held to it', () {
      expect(
        check((t) {
          t['y2']!.remove('station');
          t['y2']!.remove('holds_minutes');
          t['y2']!['start'] = '12:40';
        }),
        isEmpty,
      );
    });
  });

  group('clashes gathered into stretches', () {
    List<FeastClashStretch> stretches([
      void Function(Map<String, Map<String, Object?>>)? editPlan,
      void Function(Map<String, Object?>)? editSetup,
    ]) {
      final s = setup(editSetup);
      final p = tablePlan(editPlan);
      return feastClashStretches(s, p, checkFeast(s, p));
    }

    /// The Yorkshires at 220°C beside the roast's last ten minutes, and a
    /// stuffing at 160°C beside both.
    void ovenClashes(Map<String, Map<String, Object?>> t) {
      t['y2']!['start'] = '13:30';
      t['y2']!['minutes'] = 30;
      t['y2']!['station'] = {'oven': 'main', 'shelf': 2, 'temp_c': 220};
      t['s1'] = {
        'id': 's1',
        'dish': 'gravy',
        'label': 'Stuffing bakes',
        'kind': 'passive',
        'start': '13:35',
        'minutes': 25,
        'station': {'oven': 'main', 'shelf': 3, 'temp_c': 160},
        'sources': ['line:g1'],
      };
    }

    test('a plan that passes has none', () {
      expect(stretches(), isEmpty);
    });

    test('oven clashes that overlap or chain are one stretch', () {
      final found = stretches(ovenClashes);
      expect(found.map((c) => c.toJson()), [
        {
          'when': '12:05–14:00',
          'on': 'oven',
          'tasks': ['r2', 'y2', 's1'],
          'violations': [0, 1, 2],
        },
      ]);
    });

    test('clashes far apart in the day are apart, the earliest first', () {
      final found = stretches((t) {
        ovenClashes(t);
        t['r1']!['start'] = '11:50';
      }, (s) => s['cooks'] = 1);
      expect(found.map((c) => (c.on, c.toJson()['when'])), [
        ('hands', '11:45–11:55'),
        ('oven', '12:05–14:00'),
      ]);
    });

    test('clashes on different things that share a task are one', () {
      // One cook whisks while the roast goes in, and the batter then waits
      // past its hold for the bake.
      final found = stretches((t) {
        t['r1']!['start'] = '11:50';
        t['y1']!['holds_minutes'] = 10;
      }, (s) => s['cooks'] = 1);
      expect(found.map((c) => c.toJson()), [
        {
          'when': '11:45–13:40',
          'on': 'mixed',
          'tasks': ['r1', 'y1', 'y2'],
          'violations': [0, 1],
        },
      ]);
    });

    test("the plan's own mistakes are not the cook's to decide", () {
      expect(stretches((t) => t['g1']!['minutes'] = 65), isEmpty);
    });
  });

  test('violations come in rule order, then plan order', () {
    final found = check((t) {
      t['g1']!['minutes'] = 65;
      t['r1']!['start'] = '11:50';
      t['y2']!['dish'] = 'trifle';
    }, (s) => s['cooks'] = 1);
    expect(found.map((v) => (v.rule, v.taskIds.join(','))), [
      (FeastRule.unknownDish, 'y2'),
      (FeastRule.notReadyByServing, 'g1'),
      (FeastRule.tooManyHands, 'r1,y1'),
    ]);
  });

  group('feastCheckReport', () {
    test('a passing plan is ok, exit 0', () {
      expect(feastCheckReport(tableInput()), (exitCode: 0, output: 'ok'));
    });

    test('a failing plan prints one rule per line, exit 1', () {
      final tasks = tableTaskJson();
      tasks['g1']!['minutes'] = 65;
      tasks['r1']!['start'] = '11:50';
      final report = feastCheckReport(
        tableInput(planOverride: {'tasks': tasks.values.toList()}),
      );
      expect(report.exitCode, 1);
      expect(report.output.split('\n'), hasLength(1));
    });

    test('reads the cooks as a count, or a list of cooks as its length', () {
      final tasks = tableTaskJson();
      tasks['r1']!['start'] = '11:50';
      final plan = {'tasks': tasks.values.toList()};
      String run(Object? cooks) => feastCheckReport(
        tableInput(
          setupOverride: {...setupJson(), 'cooks': cooks},
          planOverride: plan,
        ),
      ).output;
      expect(run(2), 'ok');
      expect(run(1), contains('there is 1 cook'));
      expect(
        run([
          {'id': 'a', 'name': 'A'},
          {'id': 'b', 'name': 'B'},
        ]),
        'ok',
      );
      expect(
        feastCheckReport(
          tableInput(setupOverride: {...setupJson(), 'cooks': 5}),
        ).exitCode,
        2,
      );
    });

    test('as JSON, the rule, the sentence and the tasks', () {
      final tasks = tableTaskJson();
      tasks['r1']!['start'] = '11:50';
      final report = feastCheckReport(
        tableInput(
          setupOverride: {...setupJson(), 'cooks': 1},
          planOverride: {'tasks': tasks.values.toList()},
        ),
        asJson: true,
      );
      expect(jsonDecode(report.output), {
        'violations': [
          {
            'rule': 'tooManyHands',
            'message':
                '"Roast in" (Vegan roast) and "Whisk the batter" (Yorkshires) '
                'both need hands at 11:50, but there is 1 cook.',
            'tasks': ['r1', 'y1'],
          },
        ],
        'clashes': [
          {
            'when': '11:45–11:55',
            'on': 'hands',
            'tasks': ['r1', 'y1'],
            'violations': [0],
          },
        ],
      });
    });

    test("reads the setup's timers", () {
      final tasks = tableTaskJson();
      tasks['y2']!['start'] = '13:57';
      tasks['y2']!['minutes'] = 3;
      final report = feastCheckReport(
        tableInput(planOverride: {'tasks': tasks.values.toList()}),
      );
      expect(report.exitCode, 1);
      expect(report.output, contains('at least 20 min'));
    });

    test('input that is not a setup and a plan is exit 2, naming the path', () {
      expect(feastCheckReport('[]').exitCode, 2);
      final report = feastCheckReport(
        tableInput(planOverride: {'tasks': 'none'}),
      );
      expect(report, (
        exitCode: 2,
        output: 'invalid: plan.tasks: expected a list',
      ));
    });
  });

  group('what a moved plan leaves clashing', () {
    // Half an hour earlier but for the roast and the Yorkshires, already in
    // the oven: the carving comes before the roast is done.
    FeastPlan moved() =>
        tablePlan().nudged(-30, started: const {'y1', 'r1', 'r2', 'y2'});

    test('a job before what it waits on, and nothing about the table', () {
      final all = checkFeast(setup(), moved()).map((v) => v.rule).toSet();
      expect(all, contains(FeastRule.offHeatTooLong));
      final left = feastClashesLeft(setup(), moved(), done: const {});
      expect(left.map((v) => v.rule).toSet(), {FeastRule.startsTooEarly});
      expect(left.single.taskIds, ['r2', 'r3']);
    });

    test('nothing about a job that is done', () {
      for (final done in ['r2', 'r3']) {
        expect(feastClashesLeft(setup(), moved(), done: {done}), isEmpty);
      }
    });
  });
}
