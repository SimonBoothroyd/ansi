/// Christmas as the owner ran it, held to the checker: six dishes, one cook,
/// one oven with four shelf places and four temperatures. The fixture is
/// `__fixtures__/feast_christmas.json`, shared with the bundle's parity
/// corpus (`tool/feast_parity.dart`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests run from `app/`.
const _path =
    '../supabase/functions/_shared/prompts/__fixtures__/feast_christmas.json';

void main() {
  final fixture =
      jsonDecode(File(_path).readAsStringSync()) as Map<String, Object?>;
  final setup = FeastSetup.fromJson(fixture['setup']);
  final plans = fixture['plans']! as Map<String, Object?>;
  FeastPlan plan(String name) => FeastPlan.fromJson(plans[name]);

  test('the draft at every recipe figure clashes in two stretches, the '
      'hands first and then the whole oven', () {
    final draft = plan('at_recipe');
    final found = checkFeast(setup, draft);
    expect(found.map((v) => v.rule).toSet(), {
      FeastRule.ovenTwoTemperatures,
      FeastRule.tooManyHands,
    });
    final stretches = feastClashStretches(setup, draft, found);
    expect(stretches.map((c) => (c.on, c.toJson()['when'])), [
      ('hands', '11:45–12:15'),
      ('oven', '12:50–14:00'),
    ]);
    // Every oven clash, the four temperatures among them, is one question.
    expect(
      stretches.last.violations.length,
      found.where((v) => v.rule == FeastRule.ovenTwoTemperatures).length,
    );
    expect(stretches.last.taskIds, containsAll(['nr-bake', 'st-bake']));
  });

  test('both whole oven plans pass, every hot dish off the heat at 14:00', () {
    for (final name in ['all_200', 'then_220']) {
      expect(checkFeast(setup, plan(name)), isEmpty, reason: name);
    }
  });

  test('a dish moved off its recipe figure cooks as long as the cook says: '
      'shorter at 200° passes, the same minutes at its own 160° do not', () {
    expect(checkFeast(setup, plan('moved_short')), isEmpty);
    final found = checkFeast(setup, plan('short_at_recipe'));
    final cut = found.where((v) => v.rule == FeastRule.timerCutShort);
    expect(cut.single.taskIds, ['st-bake']);
    expect(
      cut.single.message,
      '"Stuffing balls in at 160° for 20 min" (Sage & Onion Stuffing) runs '
      '20 min, but the recipe gives timer:sage-onion-stuffing.2.1 at least '
      '25 min.',
    );
  });

  test('a cold dish, with nothing on the oven or hob, is never held to the '
      'table', () {
    final json =
        jsonDecode(jsonEncode(fixture['setup'])) as Map<String, Object?>;
    (json['dishes']! as List).add({'id': 'trifle', 'title': 'Trifle'});
    (json['required_sources']! as List).add('step:trifle.1');
    final tasks = [
      ...((jsonDecode(jsonEncode(plans['all_200'])) as Map)['tasks'] as List),
      {
        'id': 'tr-make',
        'dish': 'trifle',
        'label': 'Layer the trifle, into the fridge',
        'kind': 'hands',
        'start': '09:30',
        'minutes': 30,
        'sources': ['step:trifle.1'],
      },
    ];
    expect(
      checkFeast(
        FeastSetup.fromJson(json),
        FeastPlan.fromJson({'tasks': tasks}),
      ),
      isEmpty,
    );
  });

  test('stuffing baked early to wait is refused', () {
    final found = checkFeast(setup, plan('baked_early'));
    expect(found.map((v) => v.rule), [FeastRule.offHeatTooLong]);
    expect(
      found.single.message,
      startsWith(
        '"Stuffing balls in at 200°" (Sage & Onion Stuffing) comes off the '
        'heat at 12:55, 65 min before serving at 14:00.',
      ),
    );
  });
}
