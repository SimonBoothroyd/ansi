/// Code's first draft (`feast_plan_draft.dart`): every dish at its recipe's
/// figures, timed back from serving, dry prep before the heat, shelves and
/// rings first free. It keeps the cook's clashes and breaks none of the
/// plan's own rules.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_breakdown.dart';
import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_plan_draft.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests run from `app/`.
const _christmasPath =
    '../supabase/functions/_shared/prompts/__fixtures__/feast_christmas.json';

/// One breakdown task, in the breakdown's own JSON.
Map<String, Object?> _task(
  String id, {
  String kind = 'passive',
  int low = 10,
  int? high,
  String place = 'none',
  int? temp,
  List<String> after = const [],
  int? holds,
  bool prep = false,
  int? timerSeconds,
}) => {
  'id': id,
  'label': 'Do $id',
  'kind': kind,
  'minutes_low': low,
  'minutes_high': high ?? low,
  'place': place,
  'temp_c': temp,
  'after': after,
  'sources': ['step:$id', if (timerSeconds != null) 'timer:$id.1'],
  'holds_minutes': holds,
  'prep': prep,
  'timer': timerSeconds == null
      ? null
      : {'low_seconds': timerSeconds, 'high_seconds': timerSeconds},
};

FeastBreakdown _breakdown(String dish, List<Map<String, Object?>> tasks) =>
    FeastBreakdown.fromJson({'dish': dish, 'tasks': tasks});

FeastSetup _setup({
  List<String> dishes = const ['roast'],
  int shelves = 2,
  int rings = 2,
  int cooks = 1,
}) => FeastSetup(
  serveAt: parseClock('13:00'),
  kitchen: FeastKitchen(
    ovens: [FeastOven(id: 'oven', name: 'the oven', shelves: shelves)],
    hobRings: rings,
  ),
  cooks: cooks,
  dishes: [for (final d in dishes) FeastDish(id: d, title: d)],
);

String _at(FeastPlan plan, String id) => formatClock(plan.taskById(id)!.start);

void main() {
  test('a dish is timed back from serving: its last heat ends at serving '
      'less its rest, and each task ends when the next starts', () {
    final setup = _setup();
    final plan = feastPlanDraft(setup, [
      _breakdown('roast', [
        _task('roast-1', kind: 'hands', low: 5, high: 8),
        _task(
          'roast-2',
          low: 60,
          high: 70,
          place: 'oven',
          temp: 180,
          after: ['roast-1'],
          timerSeconds: 3600,
        ),
        _task('roast-3', after: ['roast-2'], timerSeconds: 600),
      ]),
    ]);
    // The rest, on its timer, ends at serving; the bake before it.
    expect(_at(plan, 'roast-3'), '12:50');
    expect(_at(plan, 'roast-2'), '11:50');
    // A timed task runs its timer's low end; any other its range's high end.
    expect(plan.taskById('roast-2')!.minutes, 60);
    expect(plan.taskById('roast-1')!.minutes, 8);
    expect(_at(plan, 'roast-1'), '11:42');
    expect(
      plan.taskById('roast-2')!.station,
      const OvenStation(ovenId: 'oven', shelf: 1, tempC: 180),
    );
    // A dish with a rest: off the heat at 12:50 is on time.
    expect(checkFeast(setup, plan), isEmpty);
  });

  test('dry prep goes before the first heat, back to back, the prep needed '
      'latest nearest the heat; prep waiting on prep stays after it', () {
    final setup = _setup(dishes: ['roast', 'veg']);
    final plan = feastPlanDraft(setup, [
      _breakdown('roast', [
        _task('roast-1', kind: 'hands', prep: true),
        _task(
          'roast-2',
          low: 30,
          place: 'oven',
          temp: 200,
          after: ['roast-1'],
          timerSeconds: 1800,
        ),
      ]),
      _breakdown('veg', [
        _task('veg-1', kind: 'hands', low: 5, prep: true),
        _task('veg-2', kind: 'hands', low: 5, prep: true, after: ['veg-1']),
        _task('veg-3', place: 'hob', after: ['veg-2']),
      ]),
    ]);
    // The roast is first on the heat, at 12:30; the veg's ring at 12:50.
    expect(_at(plan, 'roast-2'), '12:30');
    expect(_at(plan, 'veg-3'), '12:50');
    // Every prep task ends by 12:30, one at a time for the one cook: the
    // veg's, needed last, nearest the heat, in their own order.
    expect(_at(plan, 'veg-2'), '12:25');
    expect(_at(plan, 'veg-1'), '12:20');
    expect(_at(plan, 'roast-1'), '12:10');
    final found = checkFeast(setup, plan);
    expect(found.where((v) => v.rule == FeastRule.dryPrepAfterHeat), isEmpty);
    expect(found.where((v) => v.rule == FeastRule.tooManyHands), isEmpty);

    // Two cooks: two lanes, side by side.
    final two = feastPlanDraft(_setup(dishes: ['roast', 'veg'], cooks: 2), [
      _breakdown('roast', [
        _task('roast-1', kind: 'hands', prep: true),
        _task(
          'roast-2',
          low: 30,
          place: 'oven',
          temp: 200,
          after: ['roast-1'],
          timerSeconds: 1800,
        ),
      ]),
      _breakdown('veg', [
        _task('veg-1', kind: 'hands', low: 5, prep: true),
        _task('veg-3', place: 'hob', after: ['veg-1']),
      ]),
    ]);
    expect(_at(two, 'veg-1'), '12:25');
    expect(_at(two, 'roast-1'), '12:20');
  });

  test('shelves and rings go first free, a dish keeps its own, and with none '
      'free the checker names the clash', () {
    final setup = _setup(dishes: ['a', 'b', 'c'], rings: 1);
    Map<String, Object?> bake(String dish, int temp) => _task(
      '$dish-1',
      low: 40,
      place: 'oven',
      temp: temp,
      timerSeconds: 2400,
    );
    final plan = feastPlanDraft(setup, [
      _breakdown('a', [
        bake('a', 200),
        _task('a-2', place: 'oven', temp: 200, after: ['a-1']),
      ]),
      _breakdown('b', [bake('b', 200)]),
      _breakdown('c', [
        bake('c', 180),
        _task('c-2', place: 'hob'),
        _task('c-3', low: 5, place: 'hob'),
      ]),
    ]);
    OvenStation shelf(String id) => plan.taskById(id)!.station! as OvenStation;
    // a-1 runs 12:10–12:50, then a-2 to 13:00 on the same shelf; b and c
    // both 12:20–13:00 with two shelves: c is left with a's.
    expect(shelf('a-1').shelf, 1);
    expect(shelf('a-2').shelf, 1);
    expect(shelf('b-1').shelf, 2);
    expect(shelf('c-1').shelf, 1);
    // Each at its recipe's figure.
    expect(shelf('c-1').tempC, 180);
    final found = checkFeast(setup, plan);
    expect(found.map((v) => v.rule).toSet(), {
      FeastRule.ovenTwoTemperatures,
      FeastRule.stationDoubleBooked,
    });
    // Two pans and one ring: both on it, a clash for the cook.
    expect(plan.taskById('c-2')!.station, const HobStation(ring: 1));
    expect(plan.taskById('c-3')!.station, const HobStation(ring: 1));
  });

  test(
    'an oven warming that nothing waits on is warm when its dish goes in',
    () {
      final plan = feastPlanDraft(_setup(), [
        _breakdown('roast', [
          _task('roast-1', low: 15, place: 'oven', temp: 180),
          _task(
            'roast-2',
            low: 30,
            place: 'oven',
            temp: 180,
            timerSeconds: 1800,
          ),
        ]),
      ]);
      expect(_at(plan, 'roast-1'), '12:15');
      expect(_at(plan, 'roast-2'), '12:30');
    },
  );

  group('Christmas', () {
    final fixture =
        jsonDecode(File(_christmasPath).readAsStringSync())
            as Map<String, Object?>;
    final setup = FeastSetup.fromJson(fixture['setup']);
    final breakdowns = [
      for (final b in fixture['breakdowns']! as List)
        FeastBreakdown.fromJson(b),
    ];

    test("code's draft keeps the cook's clashes and breaks none of the "
        "plan's own rules; its oven stretch is the hand-drawn draft's", () {
      final plan = feastPlanDraft(setup, breakdowns);
      expect(plan.tasks, hasLength(20));
      final found = checkFeast(setup, plan);
      expect(found.map((v) => v.rule).toSet(), {
        FeastRule.ovenTwoTemperatures,
        FeastRule.tooManyHands,
      });
      final stretches = feastClashStretches(setup, plan, found);
      expect(stretches.map((c) => (c.on, c.toJson()['when'])), [
        ('hands', '12:35–13:30'),
        ('oven', '12:50–14:00'),
      ]);
      // Every oven task where the hand-drawn draft has it.
      final hand = FeastPlan.fromJson(
        (fixture['plans']! as Map<String, Object?>)['at_recipe'],
      );
      for (final t in hand.tasks.where((t) => t.station is OvenStation)) {
        expect(plan.taskById(t.id)!.start, t.start, reason: t.id);
        expect(plan.taskById(t.id)!.station, t.station, reason: t.id);
      }
      // The prep, before the first heat.
      expect(_at(plan, 'prep'), '11:05');
      expect(plan.taskById('prep')!.end, plan.taskById('nr-mix')!.start);
    });

    test('the first turn carries it as c1, with what the checker says', () {
      final draft = feastPlanDraftCheck(setup, breakdowns);
      expect(draft.keys, ['check', 'plan', 'ok', 'violations', 'clashes']);
      expect(draft['check'], 'c1');
      expect(draft['ok'], isFalse);
      expect((draft['clashes']! as List).length, 2);
      // The same answer a second time: the server rebuilds c1 from it.
      expect(
        jsonEncode(feastPlanDraftCheck(setup, breakdowns)),
        jsonEncode(draft),
      );
    });
  });
}
