import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart';

void main() {
  group('reading a plan', () {
    test('reads every field the model writes', () {
      final p = plan();
      final bake = p.taskById('y2')!;
      expect(bake.kind, FeastTaskKind.passive);
      expect(bake.start, 13 * 60 + 10);
      expect(bake.end, 13 * 60 + 30);
      expect(
        bake.station,
        const OvenStation(ovenId: 'main', shelf: 1, tempC: 220),
      );
      expect(bake.after, ['y1']);
      expect(bake.holdsMinutes, 30);
      expect(bake.sources, {'timer:y1'});
      expect(bake.timer, const FeastTimer(lowSeconds: 1200, highSeconds: 1500));
      expect(p.taskById('g1')!.station, const HobStation(ring: 1));
      expect(p.taskById('r1')!.cook, 'simon');
    });

    test('writes back what it read', () {
      final p = plan();
      expect(FeastPlan.fromJson(p.toJson()).toJson(), p.toJson());
      final s = setup();
      expect(s.timers, {
        'y1': const FeastTimer(lowSeconds: 1200, highSeconds: 1500),
      });
      expect(FeastSetup.fromJson(s.toJson()).toJson(), s.toJson());
      final bare = setup((s) => s.remove('timers'));
      expect(bare.timers, isEmpty);
      expect(bare.toJson(), isNot(contains('timers')));
      final held = setup(
        (s) => s['holds'] = {
          'r2': {
            'holds_minutes': 30,
            'sources': ['step:r1'],
            'prep': true,
          },
          'r3': {'holds_minutes': null},
        },
      );
      expect(held.holds['r2']!.minutes, 30);
      expect(held.holds['r2']!.sources, {'step:r1'});
      expect(held.holds['r2']!.prep, isTrue);
      expect(held.holds['r3']!.minutes, isNull);
      // A breakdown saved before the prep mark reads as not prep.
      expect(held.holds['r3']!.prep, isFalse);
      expect(FeastSetup.fromJson(held.toJson()).toJson(), held.toJson());
      expect(s.holds, isEmpty);
      expect(s.toJson(), isNot(contains('holds')));
    });

    test('ignores keys it does not know', () {
      final p = plan((t) => t['r1']!['mood'] = 'festive');
      expect(p.taskById('r1')!.label, 'Roast in');
    });

    test('a wrong field names its path', () {
      void expectError(
        void Function(Map<String, Map<String, Object?>>) edit,
        String path,
      ) {
        expect(
          () => plan(edit),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith(path),
            ),
          ),
        );
      }

      expectError((t) => t['r1']!['start'] = '25:00', 'plan.tasks[0].start');
      expectError((t) => t['r1']!['kind'] = 'stirring', 'plan.tasks[0].kind');
      expectError((t) => t['r2']!['minutes'] = -5, 'plan.tasks[1].minutes');
      expectError(
        (t) => t['r2']!['station'] = {'grill': 1},
        'plan.tasks[1].station',
      );
      expectError(
        (t) => t['y2']!['timer'] = {'low_seconds': 60, 'high_seconds': 30},
        'plan.tasks[4].timer',
      );
      expectError((t) => t['r3']!['after'] = ['r2', ''], 'plan.tasks[2].after');
    });

    test("a setup's wrong hold names its task", () {
      expect(
        () => setup(
          (s) => s['holds'] = {
            'r2': {'holds_minutes': -5},
          },
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('setup.holds["r2"].holds_minutes'),
          ),
        ),
      );
      expect(
        () => setup(
          (s) => s['holds'] = {
            'r2': {'holds_minutes': 5, 'prep': 'yes'},
          },
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('setup.holds["r2"].prep'),
          ),
        ),
      );
    });

    test("a setup's wrong timer names its key", () {
      expect(
        () => setup(
          (s) => s['timers'] = {
            'y1': {'low_seconds': 0, 'high_seconds': 60},
          },
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('setup.timers["y1"].low_seconds'),
          ),
        ),
      );
    });

    test('a setup with no serving time is refused', () {
      expect(
        () => setup((s) => s.remove('serve_at')),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('setup.serve_at'),
          ),
        ),
      );
    });
  });

  group('nudged', () {
    test('moves every task that has not started, and only those', () {
      final p = plan().nudged(10, started: {'r1', 'r2'});
      expect(p.taskById('r1')!.start, 12 * 60);
      expect(p.taskById('r2')!.start, 12 * 60 + 5);
      expect(p.taskById('r3')!.start, 13 * 60 + 40);
      expect(p.taskById('g1')!.start, 13 * 60 + 10);
    });

    test('runs early too, and keeps everything else about a task', () {
      final before = plan().taskById('y2')!;
      final after = plan().nudged(-15, started: const {}).taskById('y2')!;
      expect(after.start, before.start - 15);
      expect(after.minutes, before.minutes);
      expect(after.toJson()..remove('start'), before.toJson()..remove('start'));
    });
  });

  group('what counts as cooking', () {
    FeastTask oven({
      List<String> after = const [],
      Set<String> sources = const {'step:r1'},
      FeastTimer? timer,
      FeastTaskKind kind = FeastTaskKind.passive,
    }) => FeastTask(
      id: 'o',
      dish: 'roast',
      label: 'Oven',
      kind: kind,
      start: 600,
      minutes: 15,
      cook: kind == FeastTaskKind.hands ? 'simon' : null,
      station: const OvenStation(ovenId: 'main', shelf: 1, tempC: 200),
      after: after,
      sources: sources,
      timer: timer,
    );

    test('a bare oven job that waits on nothing is a warm-up', () {
      expect(oven().isWarmUp, isTrue);
      expect(oven().isHeated, isFalse);
    });

    test('an oven job with a timer, or covering a line, is cooking', () {
      const timer = FeastTimer(lowSeconds: 900, highSeconds: 900);
      for (final t in [
        oven(timer: timer),
        oven(sources: {'timer:r1'}),
        oven(sources: {'step:r1', 'line:r1'}),
        oven(after: ['r1']),
        oven(kind: FeastTaskKind.hands),
      ]) {
        expect(t.isWarmUp, isFalse, reason: t.toJson().toString());
        expect(t.isHeated, isTrue, reason: t.toJson().toString());
      }
    });

    test('the hob is always heat, and no station never is', () {
      const hob = FeastTask(
        id: 'h',
        dish: 'gravy',
        label: 'Simmer',
        kind: FeastTaskKind.passive,
        start: 600,
        minutes: 10,
        station: HobStation(ring: 1),
        sources: {'step:g1'},
      );
      expect(hob.isHeated, isTrue);
      const rest = FeastTask(
        id: 'r',
        dish: 'roast',
        label: 'Rest',
        kind: FeastTaskKind.passive,
        start: 600,
        minutes: 10,
        sources: {'step:r1'},
      );
      expect(rest.isHeated, isFalse);
      expect(rest.isWarmUp, isFalse);
    });
  });
}
