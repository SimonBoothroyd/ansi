/// Reading a breakdown, and holding it to the recipe it was asked about.
///
/// The example is the one `supabase/functions/_shared/prompts/feast.test.ts`
/// holds to `FEAST_BREAKDOWN_SCHEMA`, so a schema that drifts from this
/// reader fails one side or the other.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_breakdown.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:flutter_test/flutter_test.dart';

const _examplePath =
    '../supabase/functions/_shared/prompts/__fixtures__/feast_example.json';

Map<String, Object?> _example() =>
    (jsonDecode(File(_examplePath).readAsStringSync())
            as Map<String, Object?>)['breakdown']!
        as Map<String, Object?>;

const _gravySources = ['line:l-onion', 'step:gravy.1', 'timer:gravy.1.1'];

/// The example with [change] applied to its tasks' JSON.
FeastBreakdown _changed(void Function(List<Map<String, Object?>>) change) {
  final json = _example();
  final tasks = (json['tasks']! as List).cast<Map<String, Object?>>();
  change(tasks);
  return FeastBreakdown.fromJson(json);
}

List<String> _problems(FeastBreakdown b, {String dish = 'gravy'}) =>
    feastBreakdownProblems(b, dish: dish, requiredSources: _gravySources);

void main() {
  test('the schema example reads, every field', () {
    final b = FeastBreakdown.fromJson(_example());
    expect(b.dish, 'gravy');
    expect(b.tasks.map((t) => t.id), ['gravy-1', 'gravy-2']);
    final chop = b.tasks.first;
    expect(chop.kind, FeastTaskKind.hands);
    expect(chop.place, FeastPlace.none);
    expect(chop.prep, isTrue);
    expect(chop.holdsMinutes, isNull);
    expect(chop.tempC, isNull);
    final simmer = b.tasks.last;
    expect(simmer.place, FeastPlace.hob);
    expect(simmer.after, ['gravy-1']);
    expect(simmer.timer, const FeastTimer(lowSeconds: 600, highSeconds: 900));
    expect(simmer.holdsMinutes, 20);
    expect(b.holds['gravy-2']!.sources, {'step:gravy.1', 'timer:gravy.1.1'});
    expect(b.holds['gravy-1']!.prep, isTrue);
  });

  test('it passes for the recipe it was asked about', () {
    expect(_problems(FeastBreakdown.fromJson(_example())), isEmpty);
  });

  test('a field it cannot read is named by its path', () {
    expect(
      () => _changed((t) => t.first['place'] = 'grill'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('breakdown.tasks[0].place'),
        ),
      ),
    );
    expect(
      () => _changed((t) => t.last.remove('sources')),
      throwsA(isA<FormatException>()),
    );
  });

  group('a breakdown that misses its recipe', () {
    test('is for another dish', () {
      expect(_problems(FeastBreakdown.fromJson(_example()), dish: 'stuffing'), [
        'It is for the dish "gravy", not "stuffing".',
      ]);
    });

    test('has no tasks', () {
      final b = _changed((t) => t.clear());
      expect(_problems(b), contains('It has no tasks.'));
    });

    test('names two tasks alike', () {
      final b = _changed((t) => t.last['id'] = 'gravy-1');
      expect(_problems(b), contains('Two tasks are called "gravy-1".'));
    });

    test('has a task citing nothing', () {
      final b = _changed((t) {
        t.first['sources'] = <String>[];
        t.last['sources'] = [..._gravySources];
      });
      expect(_problems(b), ['"Chop 1 onion" cites no recipe work.']);
    });

    test('waits on a task it does not have', () {
      final b = _changed((t) => t.last['after'] = ['gravy-9']);
      const problem =
          '"Fry the onion, add 500 ml stock, simmer" waits on "gravy-9", '
          'which is no task.';
      expect(_problems(b), [problem]);
    });

    test('runs a range backwards', () {
      final b = _changed((t) => t.first['minutes_high'] = 1);
      expect(_problems(b), ['"Chop 1 onion" takes 3 to 1 minutes.']);
    });

    test('leaves recipe work uncovered', () {
      final b = _changed((t) => t.last['sources'] = ['step:gravy.1']);
      expect(_problems(b), ['No task covers timer:gravy.1.1.']);
    });
  });
}
