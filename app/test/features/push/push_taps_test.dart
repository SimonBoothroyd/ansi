// A pushed feast timer's buttons: Stop ticks the job (so it stops on every
// device) and stops the timer this device holds; +1 min makes the job's
// timer a minute longer everywhere, a whole minute from now once it is over.
import 'dart:async';

import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/push/presentation/push_runner.dart';
import 'package:ansi/features/timers/data/timer_providers.dart';
import 'package:ansi/features/timers/domain/cook_timer.dart';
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
  final ticks = <String>[];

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
  Future<void> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
  }) async => extended.add('$feastId:$taskId:$minutes');

  @override
  Future<void> setTick(
    String feastId,
    String taskId, {
    required bool done,
    required DateTime at,
  }) async => ticks.add('$feastId:$taskId:$done');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final now = DateTime(2026, 12, 25, 13, 31);
  late ProviderContainer container;
  late _Feasts feasts;

  setUp(() {
    feasts = _Feasts();
    container = ProviderContainer(
      overrides: timerOverrides(
        platform: FakeTimerPlatform(),
        clock: () => now,
      ),
    );
  });

  tearDown(() => container.dispose());

  CookTimers timers() => container.read(cookTimersProvider.notifier);
  Map<String, CookTimer> held() => container.read(cookTimersProvider).byId;

  test('Stop ticks the job and stops the timer held here', () async {
    timers().startFeast(
      feast: const CookTimerFeast(
        feastId: 'f-1',
        taskId: 'in',
        label: 'Roasties in',
        letter: 'R',
      ),
      recipeId: 'roast',
      dishTitle: 'Roasties',
      total: const Duration(minutes: 60),
      left: const Duration(minutes: 10),
    );
    expect(held(), contains(feastTimerId('f-1', 'in')));

    await stopPushedFeastTimer(
      timers: timers(),
      feasts: feasts,
      now: now,
      feastId: 'f-1',
      taskId: 'in',
    );
    expect(held(), isEmpty);
    expect(feasts.ticks, ['f-1:in:true']);
  });

  test('Stop on a job already ticked elsewhere writes nothing', () async {
    feasts.live = FeastLive(ticks: {'in': now});
    await stopPushedFeastTimer(
      timers: timers(),
      feasts: feasts,
      now: now,
      feastId: 'f-1',
      taskId: 'in',
    );
    expect(feasts.ticks, isEmpty);
  });

  test('+1 min makes the job’s timer a minute longer, everywhere', () async {
    await addPushedFeastMinute(
      feasts: feasts,
      now: DateTime(2026, 12, 25, 13, 10),
      feastId: 'f-1',
      taskId: 'in',
    );
    expect(feasts.extended, ['f-1:in:1']);
    expect(held(), isEmpty, reason: 'this device behaves like the others');
  });

  test(
    '+1 min on a timer already over gives a whole minute from now',
    () async {
      // The roast ended at 13:30; pressed at 13:31:20, it ends at 13:33.
      await addPushedFeastMinute(
        feasts: feasts,
        now: DateTime(2026, 12, 25, 13, 31, 20),
        feastId: 'f-1',
        taskId: 'in',
      );
      expect(feasts.extended, ['f-1:in:3']);
    },
  );

  test(
    '+1 min on a ticked job, or one the plan no longer has, does nothing',
    () async {
      await addPushedFeastMinute(
        feasts: feasts,
        now: now,
        feastId: 'f-1',
        taskId: 'gone',
      );
      feasts.live = FeastLive(ticks: {'in': now});
      await addPushedFeastMinute(
        feasts: feasts,
        now: now,
        feastId: 'f-1',
        taskId: 'in',
      );
      expect(feasts.extended, isEmpty);
    },
  );

  test('+1 min from a cold start waits to catch up, then adds the minute; '
      'if the feast never comes, it says so', () async {
    feasts.here = false;
    var waited = 0;
    final added = await addPushedFeastMinute(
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
    expect(feasts.extended, ['f-1:in:1']);

    feasts
      ..here = false
      ..extended.clear();
    final never = await addPushedFeastMinute(
      feasts: feasts,
      now: DateTime(2026, 12, 25, 13, 10),
      feastId: 'f-1',
      taskId: 'in',
      caughtUp: () async => false,
    );
    expect(never, isFalse, reason: 'the notification says so');
    expect(feasts.extended, isEmpty);
  });
}
