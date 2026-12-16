// A pushed feast timer's buttons: Stop ticks the job (so it stops on every
// device) and stops the timer this device holds; +1 min adds a minute to the
// timer held here, or starts a one-minute timer for the job when none is.
import 'dart:async';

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

class _Feasts implements FeastRepository {
  FeastLive live = FeastLive.none;
  final ticks = <String>[];

  @override
  Stream<FeastLive> watchLive(String feastId) => Stream.value(live);

  @override
  Future<FeastPlanRecord?> loadPlan(String feastId) async => _record;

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
    await addPushedFeastMinute(
      timers: timers(),
      held: container.read(cookTimersProvider),
      feasts: feasts,
      feastId: 'f-1',
      taskId: 'in',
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

  test('+1 min with no timer here starts a minute for the job', () async {
    final started = await addPushedFeastMinute(
      timers: timers(),
      held: container.read(cookTimersProvider),
      feasts: feasts,
      feastId: 'f-1',
      taskId: 'in',
    );
    expect(started, isTrue);
    final t = held()[feastTimerId('f-1', 'in')]!;
    expect(t.feast?.label, 'Roasties in');
    expect(t.feast?.letter, 'R');
    expect(t.recipeTitle, 'Roasties');
    expect(t.left(now), kTimerNudge);
  });

  test('+1 min on a timer held here adds the minute to it', () async {
    await addPushedFeastMinute(
      timers: timers(),
      held: container.read(cookTimersProvider),
      feasts: feasts,
      feastId: 'f-1',
      taskId: 'in',
    );
    final started = await addPushedFeastMinute(
      timers: timers(),
      held: container.read(cookTimersProvider),
      feasts: feasts,
      feastId: 'f-1',
      taskId: 'in',
    );
    expect(started, isFalse);
    expect(held()[feastTimerId('f-1', 'in')]!.left(now), kTimerNudge * 2);
  });

  test('+1 min for a job the plan no longer has does nothing', () async {
    final started = await addPushedFeastMinute(
      timers: timers(),
      held: container.read(cookTimersProvider),
      feasts: feasts,
      feastId: 'f-1',
      taskId: 'gone',
    );
    expect(started, isFalse);
    expect(held(), isEmpty);
  });
}
