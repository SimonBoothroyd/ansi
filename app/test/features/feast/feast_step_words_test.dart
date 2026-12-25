// The plan as steps: anything that cooks is put in and taken out, each at its
// own time, and the way out says what it is about in the plan's own words.
import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_steps.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart' as fx;

/// Tests run from `app/`.
const _christmas =
    '../supabase/functions/_shared/prompts/__fixtures__/feast_christmas.json';

void main() {
  test('what cooks is two steps, everything else is one, in time order', () {
    expect(
      [
        for (final s in feastSteps(fx.plan()))
          '${formatClock(s.at)} ${s.id} ${s.kind.name}',
      ],
      [
        '11:45 y1 hands',
        '12:00 r1 hands',
        '12:05 r2 putIn',
        '13:00 g1 putIn',
        '13:05 r2-out takeOut',
        '13:10 y2 putIn',
        '13:30 y2-out takeOut',
        '13:30 r3 hands',
        '13:40 g1-out takeOut',
      ],
    );
  });

  test('a real plan reads right all the way down', () {
    final fixture =
        jsonDecode(File(_christmas).readAsStringSync()) as Map<String, Object?>;
    final plan = FeastPlan.fromJson(
      (fixture['plans']! as Map<String, Object?>)['all_200'],
    );
    final said = {
      for (final s in feastSteps(plan)) s.id: '${s.words} [${s.does}]',
    };
    expect(said['nr-bake'], 'Nut roast in at 200°, foil on [It’s in]');
    expect(said['nr-bake-out'], 'Take out the nut roast [It’s out]');
    expect(said['st-bake-out'], 'Take out the stuffing balls [It’s out]');
    expect(
      said['mash-boil-out'],
      'Take the mash potatoes off the heat [It’s off]',
    );
    expect(said['oven-on'], 'Oven on at 200° [It’s on]');
    expect(said, isNot(contains('oven-on-out')), reason: 'nothing comes out');
    // The oil heats and the potatoes go straight in: one step, one tap.
    expect(said, isNot(contains('ro-oil-out')));
    expect(said['ro-roast'], contains('[It’s in]'));
    expect(
      feastSteps(plan).firstWhere((s) => s.id == 'ro-roast').before!.id,
      'ro-oil',
    );
    expect(said['nr-stand'], 'Nut roast out, stands [Start]');
    expect(said, isNot(contains('nr-stand-out')));
  });

  test('the thing cooked is named only when the label names it', () {
    const labels = {
      'Bake the nut roast, covered with foil': 'the nut roast',
      'Put the parsnips and potatoes in': 'the parsnips and potatoes',
      'Roast the parsnips and potatoes, turning often':
          'the parsnips and potatoes',
      'Yorkshires in at 220°': 'the yorkshires',
      'BBQ beans in': 'the BBQ beans',
      'Simmer the gravy until thick': 'the gravy',
      'Simmer until thick': null,
      'Everything into the pan, bring to the boil': null,
      'Gravy simmers': null,
      'Bake it all': null,
    };
    expect({for (final l in labels.keys) l: feastCookedThing(l)}, labels);
  });

  test('a way out that cannot name it keeps the plan’s words under it', () {
    final out = feastSteps(fx.plan()).firstWhere((s) => s.id == 'g1-out');
    expect(out.words, 'Take it off the heat');
    expect(out.under, 'Gravy simmers');
    expect(out.does, 'It’s off');
  });

  group('where a step stands', () {
    final day = DateTime(2026, 12, 25);
    FeastStepState stands(
      String id,
      String now, {
      String? started,
      String? ticked,
    }) {
      DateTime on(String c) => day.add(Duration(minutes: parseClock(c)));
      final live = FeastLive(
        starts: {'r2': ?(started == null ? null : on(started))},
        ticks: {'r2': ?(ticked == null ? null : on(ticked))},
      );
      final plan = live.apply(fx.plan(), day: day);
      return feastStepState(
        feastSteps(plan).firstWhere((s) => s.id == id),
        FeastKitchenNow(
          plan: plan,
          live: live,
          serveAt: parseClock('14:00'),
          now: parseClock(now),
        ),
      );
    }

    test('in, then out', () {
      expect(stands('r2', '12:00'), FeastStepState.coming);
      expect(stands('r2', '12:06'), FeastStepState.due);
      expect(
        stands('r2-out', '13:20'),
        FeastStepState.coming,
        reason: 'never in',
      );
      expect(stands('r2', '12:12', started: '12:11'), FeastStepState.done);
      expect(
        stands('r2-out', '12:12', started: '12:11'),
        FeastStepState.running,
      );
      expect(
        stands('r2-out', '13:11', started: '12:11'),
        FeastStepState.timeUp,
      );
      expect(
        stands('r2-out', '13:11', started: '12:11', ticked: '13:11'),
        FeastStepState.done,
      );
    });
  });
}
