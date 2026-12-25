// The feast on its day, kept going on this device: what the kitchen has said
// is in rings here, nothing starts by itself, each step prompts as its time
// comes round, a feast timer stopped is a tap, and a tick stops its timer.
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
        'after': ['in'],
      },
    ],
  },
  fingerprint: 'fp',
);

/// The feast, its plan and what the kitchen has done as the repository streams
/// them (each reader first gets what is there now, as a watch does), and
/// the taps it is asked for.
class _Feasts implements FeastRepository {
  FeastLive _now = FeastLive.none;
  final _changes = StreamController<FeastLive>.broadcast();

  @override
  Future<FeastPlanRecord?> loadPlan(String feastId) async => _record;

  /// The kitchen taps: every reader hears it.
  void live(FeastLive live) => _changes.add(_now = live);
  final taps = <String>[];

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

  /// The minutes given to timers, as each press wrote them.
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

DateTime _at(int hour, int minute, [int second = 0]) =>
    DateTime(2026, 12, 25, hour, minute, second);

/// The roasties said to be in at 12:30.
final _in = FeastLive(starts: {'in': _at(12, 30)});

void main() {
  _onTheDay(
    'nothing starts by itself: a timer rings once someone says it is '
    'in, for its whole time',
    _at(12, 40),
    (tester, k) async {
      expect(_held(k.container), isEmpty);
      expect(k.platform.asked, 1, reason: 'asked as the feast is armed');
      k.live(FeastLive(starts: {'in': _at(12, 39, 30)}));
      await tester.pump();
      await tester.pump();
      final roast = _held(k.container)[feastTimerId('f-1', 'in')]!;
      expect(roast.feast?.label, 'Take out the roasties');
      expect(roast.feast?.does, 'It’s out');
      expect(roast.feast?.letter, 'R');
      expect(roast.endsAt, _at(13, 39, 30));
      expect(_held(k.container), hasLength(1));
    },
  );

  _onTheDay(
    'each step prompts once as its time comes round, with the button '
    'that says it is in',
    _at(12, 14),
    (tester, k) async {
      expect(k.platform.prompted, isEmpty);
      k.setClock(_at(12, 15));
      await tester.pump(kFeastOnTheDayEvery);
      expect(k.platform.prompted, [
        'feast:f-1:peel:start: Peel the potatoes · Roasties · start by 12:15',
      ]);
      k.setClock(_at(12, 16));
      await tester.pump(kFeastOnTheDayEvery);
      expect(k.platform.prompted, hasLength(1));
      k.setClock(_at(12, 30));
      await tester.pump(kFeastOnTheDayEvery);
      expect(
        k.platform.prompted.last,
        'feast:f-1:in:start: Roasties in · Roasties · tap “It’s in” once it is '
        '[It’s in]',
      );
    },
  );

  _onTheDay(
    'what was put in early does not prompt, nor does a rest',
    _at(12, 29),
    (tester, k) async {
      k.live(FeastLive(starts: {'in': _at(12, 28)}));
      await tester.pump();
      k.setClock(_at(13, 40));
      await tester.pump(kFeastOnTheDayEvery);
      expect(k.platform.prompted, isEmpty);
    },
  );

  _onTheDay(
    'a feast timer stopped is It’s out, which starts the rest',
    _at(13, 29),
    (tester, k) async {
      k.live(_in);
      await tester.pump();
      await tester.pump();
      k.container
          .read(cookTimersProvider.notifier)
          .stop(feastTimerId('f-1', 'in'));
      await tester.pump();
      await tester.pump();
      expect(k.feasts.taps, ['starts rest ends in']);
      // Not started again while the tick is on its way.
      await tester.pump(kFeastOnTheDayEvery);
      expect(_held(k.container), isEmpty);
    },
  );

  _onTheDay(
    'a tick from anywhere, or the start taken back, stops its timer '
    'and writes nothing back',
    _at(12, 40),
    (tester, k) async {
      for (final after in [
        FeastLive(starts: _in.starts, ticks: {'in': _at(12, 41)}),
        FeastLive.none,
      ]) {
        k.live(_in);
        await tester.pump();
        await tester.pump();
        expect(_held(k.container), hasLength(1));
        k.live(after);
        await tester.pump();
        await tester.pump();
        expect(_held(k.container), isEmpty);
      }
      expect(k.feasts.taps, isEmpty);
    },
  );

  _onTheDay(
    'armed again with the clock set back, a job prompts as it starts',
    _at(12, 40),
    (tester, k) async {
      k.setClock(_at(12, 15));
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
    k.live(_in);
    await tester.pump();
    expect(_held(k.container), isEmpty);
    await tester.pump(kFeastOnTheDayEvery);
    expect(k.platform.prompted, isEmpty);
  });

  _onTheDay(
    'a held timer follows its plan when +1 min is pressed anywhere',
    _at(12, 40),
    (tester, k) async {
      k.live(_in);
      await tester.pump();
      await tester.pump();
      k.live(FeastLive(starts: _in.starts, extended: const {'in': 2}));
      await tester.pump();
      await tester.pump();
      final roast = _held(k.container)[feastTimerId('f-1', 'in')]!;
      expect(roast.endsAt, _at(13, 32));
      expect(k.feasts.extended, isEmpty, reason: 'following is not pressing');
    },
  );

  _onTheDay(
    '+1 min on a timer held here is a minute for everyone',
    _at(12, 40),
    (tester, k) async {
      k.live(_in);
      await tester.pump();
      await tester.pump();
      k.container
          .read(cookTimersProvider.notifier)
          .adjust(feastTimerId('f-1', 'in'), kTimerNudge);
      await tester.pump();
      expect(k.feasts.extended, ['in:1']);
      // The plan hears of it, and the timer stays at its new end.
      k.live(FeastLive(starts: _in.starts, extended: const {'in': 1}));
      await tester.pump(kFeastOnTheDayEvery);
      expect(
        _held(k.container)[feastTimerId('f-1', 'in')]!.endsAt,
        _at(13, 31),
      );
      expect(k.feasts.extended, hasLength(1));
    },
  );
}
