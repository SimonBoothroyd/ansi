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
}
