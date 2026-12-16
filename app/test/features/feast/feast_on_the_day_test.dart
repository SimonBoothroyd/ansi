// The feast on its day, kept going on this device: the plan's timers start
// themselves at their planned times, each job prompts as its start comes
// round, a feast timer stopped is a tick, and a tick stops its timer.
import 'dart:async';

import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/presentation/feast_on_the_day.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/timers/data/timer_providers.dart';
import 'package:ansi/features/timers/domain/cook_timer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/fake_timer_platform.dart';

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
        'id': 'heat',
        'dish': 'roast',
        'label': 'Oven heats',
        'kind': 'passive',
        'start': '12:00',
        'minutes': 15,
        'station': {'oven': 'oven', 'shelf': 1, 'temp_c': 200},
      },
      {
        'id': 'peel',
        'dish': 'roast',
        'label': 'Peel the potatoes',
        'kind': 'hands',
        'start': '12:15',
        'minutes': 15,
      },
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
      {
        'id': 'rest',
        'dish': 'roast',
        'label': 'Roasties rest',
        'kind': 'passive',
        'start': '13:30',
        'minutes': 10,
      },
    ],
  },
  fingerprint: 'fp',
);

/// The feast, its plan and its ticks and nudges as the repository streams
/// them (each reader first gets what is there now, as a watch does), and
/// the ticks it is asked for.
class _Feasts implements FeastRepository {
  FeastLive _now = FeastLive.none;
  final _changes = StreamController<FeastLive>.broadcast();

  /// The kitchen ticks or nudges: every reader hears it.
  void live(FeastLive live) => _changes.add(_now = live);
  final ticks = <String>[];

  @override
  Stream<Feast?> watchFeast(String feastId) => Stream.value(_feast);

  @override
  Stream<FeastPlanRecord?> watchPlan(String feastId) => Stream.value(_record);

  @override
  Stream<FeastLive> watchLive(String feastId) => Stream.multi((reader) {
    reader.add(_now);
    final sub = _changes.stream.listen(reader.add);
    reader.onCancel = sub.cancel;
  });

  @override
  Future<void> setTick(
    String feastId,
    String taskId, {
    required bool done,
    required DateTime at,
  }) async => ticks.add('$feastId:$taskId:$done');

  /// The minutes given to timers, as each press wrote them.
  final extended = <String>[];

  @override
  Future<void> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
  }) async => extended.add('$feastId:$taskId:$minutes');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _Kitchen = ({
  ProviderContainer container,
  FakeTimerPlatform platform,
  _Feasts feasts,
  void Function(FeastLive) live,
  void Function(DateTime) setClock,
});

/// The feast armed at [at], as the plan's page arms it on the day.
Future<_Kitchen> _arm(WidgetTester tester, DateTime at) async {
  var now = at;
  final platform = FakeTimerPlatform();
  final feasts = _Feasts();
  addTearDown(feasts._changes.close);
  final container = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(() => now),
      feastRepositoryProvider.overrideWithValue(feasts),
      ...timerOverrides(platform: platform, clock: () => now),
    ],
  )..listen(feastOnTheDayProvider('f-1'), (_, _) {});
  await tester.pump();
  await tester.pump();
  return (
    container: container,
    platform: platform,
    feasts: feasts,
    live: feasts.live,
    setClock: (DateTime t) => now = t,
  );
}

/// [body] with the feast armed at [at]; the container goes before the test
/// ends, and its clocks with it.
void _onTheDay(
  String name,
  DateTime at,
  Future<void> Function(WidgetTester tester, _Kitchen k) body,
) => testWidgets(name, (tester) async {
  final k = await _arm(tester, at);
  try {
    await body(tester, k);
  } finally {
    k.container.dispose();
  }
});

Map<String, CookTimer> _held(ProviderContainer c) =>
    c.read(cookTimersProvider).byId;

void main() {
  _onTheDay(
    'a running timer of the plan starts itself with what is left '
    'of it, and the next at its start',
    DateTime(2026, 12, 25, 12, 40),
    (tester, k) async {
      final roast = _held(k.container)[feastTimerId('f-1', 'in')];
      expect(roast, isNotNull);
      expect(roast!.feast?.label, 'Roasties in');
      expect(roast.feast?.letter, 'R');
      expect(roast.left(DateTime(2026, 12, 25, 12, 40)).inMinutes, 50);
      // The oven heating is a place, not a timer; the rest is still to come.
      expect(_held(k.container), hasLength(1));
      expect(k.platform.asked, 1, reason: 'asked as the feast is armed');

      k.setClock(DateTime(2026, 12, 25, 13, 31));
      await tester.pump(kFeastOnTheDayEvery);
      expect(_held(k.container), contains(feastTimerId('f-1', 'rest')));
    },
  );

  _onTheDay(
    'a job prompts once as its start comes round',
    DateTime(2026, 12, 25, 12, 14),
    (tester, k) async {
      expect(k.platform.prompted, isEmpty);
      k.setClock(DateTime(2026, 12, 25, 12, 15));
      await tester.pump(kFeastOnTheDayEvery);
      expect(k.platform.prompted, [
        'feast:f-1:peel:start: Peel the potatoes · Roasties · start by 12:15',
      ]);
      k.setClock(DateTime(2026, 12, 25, 12, 16));
      await tester.pump(kFeastOnTheDayEvery);
      expect(k.platform.prompted, hasLength(1));
    },
  );

  _onTheDay('a feast timer stopped is a tick', DateTime(2026, 12, 25, 12, 40), (
    tester,
    k,
  ) async {
    k.container
        .read(cookTimersProvider.notifier)
        .stop(feastTimerId('f-1', 'in'));
    await tester.pump();
    expect(k.feasts.ticks, ['f-1:in:true']);
    // Not started again while the tick is on its way.
    await tester.pump(kFeastOnTheDayEvery);
    expect(_held(k.container), isEmpty);
  });

  _onTheDay(
    'a tick from anywhere stops its timer, and writes nothing back',
    DateTime(2026, 12, 25, 12, 40),
    (tester, k) async {
      expect(_held(k.container), hasLength(1));
      k.live(FeastLive(ticks: {'in': DateTime(2026, 12, 25, 12, 41)}));
      await tester.pump();
      await tester.pump();
      expect(_held(k.container), isEmpty);
      expect(k.feasts.ticks, isEmpty);
    },
  );

  _onTheDay(
    'armed again with the clock set back, a job prompts as it starts',
    DateTime(2026, 12, 25, 12, 40),
    (tester, k) async {
      k.setClock(DateTime(2026, 12, 25, 12, 15));
      k.container
        ..invalidate(feastOnTheDayProvider('f-1'))
        // As the page reads it when it opens again.
        ..read(feastOnTheDayProvider('f-1'));
      await tester.pump();
      await tester.pump();
      expect(k.platform.prompted, hasLength(1));
      expect(k.platform.prompted.single, contains('Peel the potatoes'));
    },
  );

  _onTheDay('another day arms nothing', DateTime(2026, 12, 24, 12, 40), (
    tester,
    k,
  ) async {
    expect(_held(k.container), isEmpty);
    await tester.pump(kFeastOnTheDayEvery);
    expect(k.platform.prompted, isEmpty);
  });
  _onTheDay(
    'a held timer follows its plan when +1 min is pressed anywhere',
    DateTime(2026, 12, 25, 12, 40),
    (tester, k) async {
      k.live(const FeastLive(extended: {'in': 2}));
      await tester.pump();
      final roast = _held(k.container)[feastTimerId('f-1', 'in')]!;
      expect(roast.endsAt, DateTime(2026, 12, 25, 13, 32));
      expect(k.feasts.extended, isEmpty, reason: 'following is not pressing');
    },
  );

  _onTheDay(
    '+1 min on a timer held here is a minute for everyone',
    DateTime(2026, 12, 25, 12, 40),
    (tester, k) async {
      k.container
          .read(cookTimersProvider.notifier)
          .adjust(feastTimerId('f-1', 'in'), kTimerNudge);
      await tester.pump();
      expect(k.feasts.extended, ['f-1:in:1']);
      // The plan hears of it, and the timer stays at its new end.
      k.live(const FeastLive(extended: {'in': 1}));
      await tester.pump(kFeastOnTheDayEvery);
      expect(
        _held(k.container)[feastTimerId('f-1', 'in')]!.endsAt,
        DateTime(2026, 12, 25, 13, 31),
      );
      expect(k.feasts.extended, hasLength(1));
    },
  );
}
