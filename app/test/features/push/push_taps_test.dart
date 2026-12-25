// The buttons on a feast's notifications, pushed or this device's own: It's in
// starts a timer, It's out ends it, +1 min makes it longer, each everywhere;
// a feast that is not here yet is waited for.
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/data/feast_taps.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/push/presentation/push_runner.dart';
import 'package:ansi/features/timers/data/timer_providers.dart';
import 'package:ansi/features/timers/domain/cook_timer.dart';
import 'package:ansi/features/timers/domain/timer_platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/fake_timer_platform.dart';

const _record = FeastPlanRecord(
  feastId: 'f-1',
  setup: {
    'serve_at': '14:00',
    'kitchen': {
      'ovens': [
        {'id': 'oven', 'name': 'the oven', 'shelves': 2},
      ],
      'hob_rings': 4,
    },
    'cooks': 2,
    'dishes': [
      {'id': 'roast', 'title': 'Roasties'},
    ],
  },
  plan: {
    'tasks': [
      {
        'id': 'in',
        'dish': 'roast',
        'label': 'Roasties in',
        'kind': 'passive',
        'start': '12:30',
        'minutes': 60,
        'station': {'oven': 'oven', 'shelf': 1, 'temp_c': 200},
        'timer': {'low_seconds': 3600, 'high_seconds': 3600},
      },
    ],
  },
  fingerprint: 'fp',
);

final _feast = Feast(
  id: 'f-1',
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60,
  eaterIds: const [],
  guests: 0,
  cooks: 2,
  dishes: const [],
);

class _Feasts implements FeastRepository {
  FeastLive live = FeastLive.none;
  final taps = <String>[];

  @override
  Stream<FeastLive> watchLive(String feastId) => Stream.value(live);

  /// False until the feast and its plan have reached this device.
  bool here = true;

  @override
  Future<FeastPlanRecord?> loadPlan(String feastId) async =>
      here ? _record : null;

  @override
  Stream<Feast?> watchFeast(String feastId) =>
      Stream.value(here ? _feast : null);

  final extended = <String>[];

  @override
  Future<String> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
    FeastTap? move,
  }) async {
    extended.add('$taskId:$minutes');
    return 'x-1';
  }

  @override
  Future<void> tap(
    String feastId,
    FeastTap tap, {
    required DateTime at,
  }) async => taps.add(
    '${tap.starts.isEmpty ? '' : 'starts ${tap.starts.join(',')} '}'
            '${tap.finishes.isEmpty ? '' : 'ends ${tap.finishes.join(',')} '}'
            '${tap.slip == 0 ? '' : '+${tap.slip}'}'
        .trim(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The roast in at 12:30, as someone said.
final _in = {'in': DateTime(2026, 12, 25, 12, 30)};

void main() {
  final now = DateTime(2026, 12, 25, 13, 31);
  late _Feasts feasts;

  setUp(() => feasts = _Feasts()..live = FeastLive(starts: _in));

  Future<bool> end() =>
      endFeastTimer(feasts: feasts, now: now, feastId: 'f-1', taskId: 'in');
  Future<bool> addMinute(DateTime at, {String taskId = 'in'}) =>
      extendFeastTimer(feasts: feasts, now: at, feastId: 'f-1', taskId: taskId);

  test('It’s out ticks the job, unless someone has already', () async {
    expect(await end(), isTrue);
    expect(feasts.taps, ['ends in']);
    feasts
      ..live = FeastLive(starts: _in, ticks: {'in': now})
      ..taps.clear();
    expect(await end(), isTrue);
    expect(feasts.taps, isEmpty);
  });

  test('It’s in starts its timer, and moves dinner by what it costs; a '
      'second phone’s press writes nothing', () async {
    feasts.live = FeastLive.none;
    Future<bool> start() => startFeastStep(
      feasts: feasts,
      now: DateTime(2026, 12, 25, 13, 6),
      feastId: 'f-1',
      taskId: 'in',
    );
    expect(await start(), isTrue);
    expect(feasts.taps, ['starts in +6']);
    feasts
      ..live = FeastLive(starts: {'in': now})
      ..taps.clear();
    expect(await start(), isTrue);
    expect(feasts.taps, isEmpty);
  });

  test('+1 min makes the job’s timer a minute longer, everywhere', () async {
    await addMinute(DateTime(2026, 12, 25, 13, 10));
    expect(feasts.extended, ['in:1']);
  });

  test(
    '+1 min on a timer already over gives a whole minute from now',
    () async {
      // The roast ended at 13:30; pressed at 13:31:20, it ends at 13:33.
      await addMinute(DateTime(2026, 12, 25, 13, 31, 20));
      expect(feasts.extended, ['in:3']);
    },
  );

  test(
    '+1 min on a ticked job, or one the plan no longer has, does nothing',
    () async {
      await addMinute(now, taskId: 'gone');
      feasts.live = FeastLive(ticks: {'in': now});
      await addMinute(now);
      expect(feasts.extended, isEmpty);
    },
  );

  test('from a cold start it waits to catch up, then is kept; if the feast '
      'never comes, it says so', () async {
    feasts.here = false;
    var waited = 0;
    final added = await extendFeastTimer(
      feasts: feasts,
      now: DateTime(2026, 12, 25, 13, 10),
      feastId: 'f-1',
      taskId: 'in',
      caughtUp: () async {
        waited++;
        feasts.here = true;
        return true;
      },
    );
    expect(waited, 1);
    expect(added, isTrue);
    expect(feasts.extended, ['in:1']);

    feasts
      ..here = false
      ..extended.clear();
    final never = await endFeastTimer(
      feasts: feasts,
      now: now,
      feastId: 'f-1',
      taskId: 'in',
      caughtUp: () async => false,
    );
    expect(never, isFalse, reason: 'the notification says so');
    expect(feasts.taps, isEmpty);
  });

  test('a button on this device’s own notification is kept the same way, '
      'with no feast open', () async {
    final platform = FakeTimerPlatform();
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        feastRepositoryProvider.overrideWithValue(feasts),
        ...timerOverrides(platform: platform, clock: () => now),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(cookTimersProvider, (_, _) {})
      ..listen(pushRunnerProvider, (_, _) {});
    await pumpEventQueue();
    platform.onAction!(
      TimerAction(TimerActionKind.stop, feastTimerId('f-1', 'in')),
    );
    await pumpEventQueue();
    expect(feasts.taps, ['ends in']);

    feasts
      ..live = FeastLive.none
      ..taps.clear();
    platform.onAction!(
      TimerAction(TimerActionKind.start, feastStartKey('f-1', 'in')),
    );
    await pumpEventQueue();
    expect(feasts.taps.single, startsWith('starts in'));
  });
}
