/// The Dart half of the feast tools' contract.
///
/// `supabase/functions/_shared/prompts/feast.test.ts` holds the example in
/// `__fixtures__/feast_example.json` to the plan schema the model writes
/// under. This reads the same file with the app's own readers, so a schema
/// that drifts from `FeastPlan.fromJson` fails one side or the other. The
/// example's strict-shaped nulls (`"cook": null`, `"station": null`) are
/// the case the model sends and the hand-written fixtures do not.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests run from `app/`.
const _examplePath =
    '../supabase/functions/_shared/prompts/__fixtures__/feast_example.json';

void main() {
  final example =
      jsonDecode(File(_examplePath).readAsStringSync()) as Map<String, Object?>;

  test('the schema example parses and passes the checker', () {
    final setup = FeastSetup.fromJson(example['setup']);
    final plan = FeastPlan.fromJson(example['plan']);
    expect(plan.tasks, hasLength(5));
    expect(setup.timers['gravy.1.1'], plan.taskById('g-1')!.timer);
    expect(checkFeast(setup, plan), isEmpty);

    final prep = plan.taskById('prep-1')!;
    expect(prep.station, isNull);
    expect(prep.holdsMinutes, isNull);
    expect(prep.timer, isNull);
    expect(prep.sources, {'line:l-carrot', 'line:l-onion'});
    final heat = plan.taskById('rv-1')!;
    expect(heat.cook, isNull);
    expect(
      heat.station,
      const OvenStation(ovenId: 'oven', shelf: 1, tempC: 200),
    );
    expect(plan.taskById('g-1')!.station, const HobStation(ring: 1));
  });

  test("the breakdown's holds and prep marks read as the setup's", () {
    // As the runner builds them: each breakdown task by its id.
    final breakdown = example['breakdown']! as Map<String, Object?>;
    final tasks = (breakdown['tasks']! as List).cast<Map<String, Object?>>();
    final setupJson = {
      ...example['setup']! as Map<String, Object?>,
      'holds': {
        for (final t in tasks)
          t['id']: {
            'holds_minutes': t['holds_minutes'],
            'sources': t['sources'],
            'prep': t['prep'],
          },
      },
    };
    final setup = FeastSetup.fromJson(setupJson);
    expect(setup.holds['gravy-1']!.prep, isTrue);
    expect(setup.holds['gravy-2']!.prep, isFalse);
    expect(checkFeast(setup, FeastPlan.fromJson(example['plan'])), isEmpty);
  });

  test('the feast_check command passes it too', () {
    final report = feastCheckReport(
      jsonEncode({'setup': example['setup'], 'plan': example['plan']}),
    );
    expect(report, (exitCode: 0, output: 'ok'));
  });
}
