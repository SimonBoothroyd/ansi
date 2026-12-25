/// A Christmas dinner on the plan's page whose taps and edits are kept: what
/// one press writes is what the page shows next.
library;

import 'dart:async';

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_timeline_view.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_timer_platform.dart';
import '../../helpers/pump_app.dart';

const Size feastTablet = Size(1180, 820);
const Size feastPhone = Size(390, 844);

final _feast = Feast(
  id: 'f-1',
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60 + 30,
  eaterIds: const ['m-ada'],
  guests: 3,
  cooks: 1,
  dishes: const [],
);

Map<String, Object?> _task(
  String id,
  String dish,
  String label,
  String start,
  int minutes, {
  int? shelf,
  int? ring,
  bool alone = false,
  int tempC = 200,
  List<String> after = const [],
}) => {
  'id': id,
  'dish': dish,
  'label': label,
  'kind': alone || shelf != null ? 'passive' : 'hands',
  'start': start,
  'minutes': minutes,
  'after': after,
  if (shelf != null)
    'station': {'oven': 'oven', 'shelf': shelf, 'temp_c': tempC},
  if (ring != null) 'station': {'hob': ring},
  'sources': ['step:$dish.1'],
};

/// The dinner's plan: a nut roast, roasties and a gravy, one oven, one cook.
final feastKitchenRecord = FeastPlanRecord(
  feastId: 'f-1',
  fingerprint: 'fp',
  setup: const {
    'serve_at': '14:30',
    'kitchen': {
      'ovens': [
        {'id': 'oven', 'name': 'the oven', 'shelves': 2},
      ],
      'hob_rings': 4,
    },
    'cooks': 1,
    'dishes': [
      {'id': 'nut', 'title': 'Nut Roast'},
      {'id': 'roast', 'title': 'Roasties'},
      {'id': 'gravy', 'title': 'Gravy'},
    ],
    'required_sources': ['step:nut.1', 'step:roast.1', 'step:gravy.1'],
  },
  plan: {
    'tasks': [
      _task('peel', 'roast', 'Peel and halve 1.5 kg potatoes', '12:20', 15),
      _task('heat', 'nut', 'Heat the oven to 200°C', '12:40', 15, shelf: 1),
      _task(
        'press',
        'nut',
        'Press the nut roast mix into the lined tin',
        '12:45',
        8,
      ),
      _task(
        'nut-in',
        'nut',
        'Bake the nut roast, covered with foil',
        '13:00',
        60,
        shelf: 1,
        after: ['press'],
      ),
      _task(
        'boil',
        'roast',
        'Boil the potatoes until just tender',
        '13:02',
        10,
        ring: 1,
        alone: true,
        after: ['peel'],
      ),
      _task(
        'drain',
        'roast',
        'Drain the potatoes and shake them rough',
        '13:13',
        4,
        after: ['boil'],
      ),
      _task(
        'roast-in',
        'roast',
        'Roast the potatoes in the hot oil',
        '13:20',
        50,
        shelf: 2,
        after: ['drain'],
      ),
      _task(
        'gravy',
        'gravy',
        'Whisk the gravy over a medium heat until it thickens',
        '13:40',
        10,
        ring: 2,
      ),
      _task(
        'rest',
        'nut',
        'Rest the nut roast in its tin',
        '14:00',
        10,
        alone: true,
        after: ['nut-in'],
      ),
      _task(
        'turn',
        'nut',
        'Turn out the nut roast and slice it',
        '14:15',
        5,
        after: ['rest'],
      ),
    ],
  },
);

/// The feast's repository, in memory.
class FeastKitchen implements FeastRepository {
  FeastKitchen([this.live = FeastLive.none]);

  FeastLive live;
  final _changes = StreamController<FeastLive>.broadcast(sync: true);

  /// Each edit's changes, as they were written.
  final edits = <Map<String, FeastTask?>>[];

  void _to({
    Map<String, DateTime>? ticks,
    Map<String, DateTime>? starts,
    List<FeastNudge>? nudges,
    Map<String, int>? extended,
    List<FeastEdit>? edits,
  }) => _changes.add(
    live = FeastLive(
      ticks: ticks ?? live.ticks,
      starts: starts ?? live.starts,
      nudges: nudges ?? live.nudges,
      extended: extended ?? live.extended,
      edits: edits ?? live.edits,
    ),
  );

  @override
  Stream<Feast?> watchFeast(String feastId) => Stream.value(_feast);

  @override
  Stream<FeastPlanRecord?> watchPlan(String feastId) =>
      Stream.value(feastKitchenRecord);

  @override
  Stream<FeastLive> watchLive(String feastId) => Stream.multi((reader) {
    reader.add(live);
    final sub = _changes.stream.listen(reader.add);
    reader.onCancel = () => unawaited(sub.cancel());
  });

  @override
  Future<void> tap(
    String feastId,
    FeastTap tap, {
    required DateTime at,
  }) async => _to(
    ticks: {...live.ticks, for (final id in tap.finishes) id: at},
    starts: {...live.starts, for (final id in tap.starts) id: at},
    nudges: [
      ...live.nudges,
      if (tap.slip != 0)
        FeastNudge(id: tap.cause, minutes: tap.slip, kept: tap.kept, at: at),
    ],
  );

  @override
  Future<void> untap(String feastId, FeastTap tap) async => _to(
    ticks: {...live.ticks}..removeWhere((id, _) => tap.finishes.contains(id)),
    starts: {...live.starts}..removeWhere((id, _) => tap.starts.contains(id)),
    nudges: [
      for (final n in live.nudges)
        if (n.id != tap.cause) n,
    ],
  );

  @override
  Future<String> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
    FeastTap? move,
  }) async {
    _to(
      extended: {
        ...live.extended,
        taskId: (live.extended[taskId] ?? 0) + minutes,
      },
    );
    return 'x';
  }

  @override
  Future<String> edit(
    String feastId, {
    required Map<String, FeastTask?> changes,
    required DateTime at,
    int? serveAt,
  }) async {
    final id = 'e-${live.edits.length}';
    edits.add(changes);
    _to(
      edits: [
        ...live.edits,
        FeastEdit(id: id, at: at, changes: changes, serveAt: serveAt),
      ],
    );
    return id;
  }

  @override
  Future<void> undoEdit(String editId) async => _to(
    edits: [
      for (final e in live.edits)
        if (e.id != editId) e,
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The plan's page over [kitchen] at [now], on [window].
Future<void> pumpFeastKitchen(
  WidgetTester tester,
  Size window,
  FeastKitchen kitchen, {
  required DateTime now,
}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpAnsiApp(
    const FeastTimelineView(feastId: 'f-1'),
    overrides: [
      feastByIdProvider('f-1').overrideWith((ref) => Stream.value(_feast)),
      feastPlanRecordProvider(
        'f-1',
      ).overrideWith((ref) => Stream.value(feastKitchenRecord)),
      feastStandingProvider('f-1').overrideWith((ref) => FeastStanding.planned),
      feastCookedProvider('f-1').overrideWith((ref) => null),
      feastLiveProvider('f-1').overrideWith((ref) => kitchen.watchLive('f-1')),
      feastRepositoryProvider.overrideWithValue(kitchen),
      todayProvider.overrideWithBuild(
        (ref, notifier) => DateTime(now.year, now.month, now.day),
      ),
      clockProvider.overrideWithValue(() => now),
      currentMemberIdProvider.overrideWithValue('m-ada'),
      membersProvider.overrideWith(
        (ref) => Stream.value(const [Member(id: 'm-ada', displayName: 'Ada')]),
      ),
      weekShapeProvider.overrideWithValue(WeekShape.monday),
      homeKitchenProvider.overrideWith(
        (ref) => Stream.value(HomeKitchen.firstGuess),
      ),
      ...timerOverrides(platform: FakeTimerPlatform(), clock: () => now),
    ],
  );
  await tester.pump();
  await tester.pump();
}
