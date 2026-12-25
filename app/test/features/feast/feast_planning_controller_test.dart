/// The planning controller against a server played in memory: it reads
/// first and decides nothing from this device's rows; only a *Plan* tap
/// starts, once caught up, and the server decides; a cook's word is sent
/// once per tap, retried with the same id; and a server it cannot reach is
/// said, never taken for a feast that is gone.
library;

import 'dart:async';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_planner.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:ansi/features/feast/domain/feast_saver.dart' show FeastUploads;
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_planning_controller.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
// Riverpod 3 keeps `Override` in the misc barrel.
import 'package:hooks_riverpod/misc.dart' show Override;

const _feastId = 'f-1';
const _ada = 'm-ada';
const _jun = 'm-jun';
const _here = 'phone-a';

final _feast = Feast(
  id: _feastId,
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60,
  eaterIds: const [_ada],
  guests: 3,
  cooks: 1,
  dishes: const [
    FeastMeal(
      entryId: 'e-1',
      recipeId: 'r-roast',
      title: 'Nut Roast',
      servingsBase: 4,
    ),
    FeastMeal(
      entryId: 'e-2',
      recipeId: 'r-gravy',
      title: 'Gravy',
      servingsBase: 4,
    ),
  ],
);

Recipe _recipe(String id, String title) => Recipe(
  id: id,
  title: title,
  servingsBase: 4,
  groups: [
    IngredientGroup(
      id: 'g-$id',
      items: [
        LineItem(
          id: 'l-$id',
          ingredientName: 'Onion',
          quantity: 1,
          unit: pieces,
        ),
      ],
    ),
  ],
  steps: ['Make the $title.'],
);

class _Feasts implements FeastRepository {
  Feast? feast = _feast;
  FeastPlanRecord? record;

  @override
  Future<Feast?> loadFeast(String feastId) async => feast;

  @override
  Future<FeastPlanRecord?> loadPlan(String feastId) async => record;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Kitchens implements HomeKitchenRepository {
  HomeKitchen? kitchen = HomeKitchen.firstGuess;

  @override
  Future<HomeKitchen?> loadKitchen() async => kitchen;

  @override
  Future<void> setKitchen(HomeKitchen k) async => kitchen = k;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The server, in memory: a feast, its plan and its newest run, as the test
/// sets them; every call recorded.
class _Server implements FeastRunRepository {
  FeastReadFeast? feast = FeastReadFeast(
    id: _feastId,
    name: 'Christmas dinner',
    day: DateTime(2026, 12, 24),
    eatAt: 14 * 60,
  );
  FeastReadPlan? plan;
  FeastRun? run;
  DateTime now = DateTime.utc(2026, 12, 20, 11, 4);

  /// While true, every call fails as no network does.
  bool unreachable = false;
  int reads = 0;
  final starts = <(String runId, FeastStartMode mode, String? replace)>[];

  /// Every start's run id, those that never arrived included.
  final attempts = <String>[];
  final replies = <(String replyId, FeastReplyKind kind, String? answer)>[];

  /// What the next reply answers; sent by default.
  FeastReplyOutcome Function(FeastReplyKind kind)? replyAnswer;
  final bell = StreamController<FeastBell>.broadcast();

  @override
  Future<FeastPlanningRead> read(
    String feastId, {
    bool withPlan = false,
  }) async {
    reads++;
    if (unreachable) throw const FeastUnreachable('offline');
    return FeastPlanningRead(now: now, feast: feast, plan: plan, run: run);
  }

  @override
  Future<FeastStartOutcome> start(
    FeastRunRequest request, {
    required String runId,
    required FeastStartMode mode,
    String? replace,
  }) async {
    attempts.add(runId);
    if (unreachable) throw const FeastUnreachable('offline');
    starts.add((runId, mode, replace));
    final going = run;
    if (going != null && going.status.going) return FeastStartGoing(going.id);
    run = FeastRun(
      id: runId,
      feastId: request.feastId,
      fingerprint: request.fingerprint,
      status: FeastRunStatus.queued,
      createdAt: DateTime.utc(2026, 12, 20, 11),
      requestedBy: _ada,
      requestedDevice: _here,
      dishes: [
        for (final (i, d) in request.dishes.indexed)
          FeastRunDish(
            idx: i,
            title: d.title,
            progress: FeastDishProgress.waiting,
          ),
      ],
    );
    return FeastStarted(runId);
  }

  @override
  Future<FeastReplyOutcome> reply(
    String runId,
    FeastReplyKind kind, {
    required String replyId,
    String? toolUseId,
    String? answer,
    int? round,
  }) async {
    if (unreachable) throw const FeastUnreachable('offline');
    replies.add((replyId, kind, answer));
    return replyAnswer?.call(kind) ?? const FeastReplySent();
  }

  @override
  Stream<FeastBell> changes(String feastId) => bell.stream;

  @override
  Stream<FeastRunStatus?> watchBadge(String feastId) =>
      Stream.value(run?.status);
}

class _Signals implements FeastSyncSignals {
  bool caughtUp = true;
  int waited = 0;
  final back = StreamController<void>.broadcast();

  @override
  Future<bool> catchUp(Duration within) async {
    waited++;
    return caughtUp;
  }

  @override
  Future<FeastUploads> uploads(Duration within) async => FeastUploads.done;

  @override
  Stream<void> backOnline() => back.stream;
}

FeastRun _run(
  FeastRunStatus status, {
  String id = 'run-1',
  FeastQuestion? question,
  List<FeastRunAnswer> answers = const [],
  List<String>? bestViolations,
  FeastRunError? error,
  String? stoppedBy,
  int round = 1,
}) => FeastRun(
  id: id,
  feastId: _feastId,
  fingerprint: 'f' * 64,
  status: status,
  createdAt: DateTime(2026, 12, 20, 11),
  round: round,
  spentUsd: 0.57,
  question: question,
  answers: answers,
  bestViolations: bestViolations,
  error: error,
  requestedBy: _jun,
  requestedDevice: 'phone-b',
  stoppedBy: stoppedBy,
  startedAt: DateTime(2026, 12, 20, 11, 2),
  planningStartedAt: DateTime(2026, 12, 20, 11, 3),
  finishedAt: status.going ? null : DateTime(2026, 12, 20, 11, 52),
  dishes: const [
    FeastRunDish(idx: 0, title: 'Nut Roast', progress: FeastDishProgress.done),
    FeastRunDish(idx: 1, title: 'Gravy', progress: FeastDishProgress.going),
  ],
);

const _oven = FeastQuestion(
  toolUseId: 'tu-1',
  topic: 'oven',
  question: 'One oven, two temperatures. What do you want to do?',
  options: [
    (label: 'All at 200°', description: 'Together.', lines: []),
    (label: 'One after another', description: 'Apart.', lines: []),
  ],
);

void main() {
  late _Feasts feasts;
  late _Kitchens kitchens;
  late _Server server;
  late _Signals signals;
  late Map<String, Recipe> recipes;
  late ProviderContainer container;

  List<Override> overrides() => [
    feastPlannerProvider.overrideWith(
      (ref) async => FeastPlanner(
        feasts: feasts,
        kitchens: kitchens,
        runs: server,
        sources: FeastPlannerSources(
          recipe: (id) async => recipes[id],
          overrides: (_) async => const {},
          memberNames: () async => {_ada: 'Ada', _jun: 'Jun'},
        ),
        device: _here,
        memberId: _ada,
      ),
    ),
    feastSyncSignalsProvider.overrideWithValue(signals),
  ];

  setUp(() {
    feasts = _Feasts();
    kitchens = _Kitchens();
    server = _Server();
    signals = _Signals();
    recipes = {
      'r-roast': _recipe('r-roast', 'Nut Roast'),
      'r-gravy': _recipe('r-gravy', 'Gravy'),
    };
    // The screen holds the controller for as long as it shows.
    container = ProviderContainer(overrides: overrides())
      ..listen(feastPlanningControllerProvider(_feastId), (_, _) {});
    addTearDown(container.dispose);
  });

  FeastPlanningController controller() =>
      container.read(feastPlanningControllerProvider(_feastId).notifier);
  FeastPlanningScreen screen() =>
      container.read(feastPlanningControllerProvider(_feastId));
  FeastPlanningState state() => screen().state;

  Future<void> open([FeastPlanIntent intent = FeastPlanIntent.show]) async {
    await controller().open(intent);
    await pumpEventQueue();
  }

  group('opening only reads', () {
    test('a cold open with nothing here that reads a question shows it, and '
        'starts nothing', () async {
      feasts.feast = null;
      kitchens.kitchen = null;
      server.run = _run(FeastRunStatus.asking, question: _oven);
      await open();
      final s = state() as FeastPlanningTimings;
      expect(s.question, _oven);
      expect(s.facts.name, 'Christmas dinner');
      expect(s.started, 'On Jun’s phone, 11:02');
      expect(server.starts, isEmpty);
      expect(signals.waited, 0, reason: 'nothing is built to plan from');
    });

    test('show never starts, whatever the read says', () async {
      await open();
      expect(state(), isA<FeastPlanningNotPlanned>());
      server.run = _run(FeastRunStatus.notQuite, bestViolations: ['x']);
      await controller().tryNow();
      expect(state(), isA<FeastPlanningNotQuite>());
      server.run = _run(FeastRunStatus.stopped);
      await controller().tryNow();
      expect(state(), isA<FeastPlanningStopped>());
      expect(server.starts, isEmpty);
    });

    test('a first read that fails is *Can’t reach Ansi*, never gone, and '
        'the next that works shows the run', () async {
      server.unreachable = true;
      await open();
      expect(state(), isA<FeastPlanningUnreachable>());
      expect(
        (state() as FeastPlanningUnreachable).nextTryAt,
        isNotNull,
        reason: 'it says when it tries again',
      );
      server
        ..unreachable = false
        ..run = _run(FeastRunStatus.recipes);
      await controller().tryNow();
      final s = state() as FeastPlanningRecipes;
      expect(s.rows.map((r) => r.progress), [
        FeastDishProgress.done,
        FeastDishProgress.going,
      ]);
    });

    test(
      'a later read that fails keeps the last state the device saw',
      () async {
        server.run = _run(FeastRunStatus.planning);
        await open();
        expect(state(), isA<FeastPlanningTimings>());
        server.unreachable = true;
        await controller().tryNow();
        expect(state(), isA<FeastPlanningTimings>());
      },
    );

    test('gone only on the server’s word', () async {
      server.feast = null;
      await open();
      expect(state(), isA<FeastPlanningGone>());
    });

    test(
      'the doorbell, the rejoin and the network’s return each read',
      () async {
        await open();
        final before = server.reads;
        server.bell.add(FeastBell.subscribed);
        await pumpEventQueue();
        server.run = _run(FeastRunStatus.recipes);
        server.bell.add(FeastBell.ring);
        await pumpEventQueue();
        expect(state(), isA<FeastPlanningRecipes>());
        signals.back.add(null);
        await pumpEventQueue();
        controller().resumed();
        await pumpEventQueue();
        expect(server.reads, before + 4);
      },
    );
  });

  group('a Plan tap', () {
    test('starts once caught up, with a run id kept for its retries, and '
        'the server decides', () async {
      await open(FeastPlanIntent.plan);
      expect(signals.waited, 1);
      expect(server.starts, hasLength(1));
      final (runId, mode, replace) = server.starts.single;
      expect(mode, FeastStartMode.plan);
      expect(replace, isNull);
      expect(state(), isA<FeastPlanningRecipes>());
      expect(server.run!.id, runId);
    });

    test('a start that cannot reach the server says so, and its retry is '
        'the same run', () async {
      await open();
      server.unreachable = true;
      await controller().plan();
      expect((state() as FeastPlanningFailed).message, feastStartUnreachable);
      expect(server.starts, isEmpty);
      server.unreachable = false;
      await controller().tryAgain();
      expect(server.starts, hasLength(1));
      expect(server.attempts, hasLength(2));
      expect(server.attempts.toSet(), hasLength(1));
    });

    test('while a run goes, a Plan tap starts nothing', () async {
      server.run = _run(FeastRunStatus.planning);
      await open(FeastPlanIntent.planAgain);
      expect(server.starts, isEmpty);
      expect(state(), isA<FeastPlanningTimings>());
    });

    test(
      'a plan kept: *Plan* shows it, *Plan again* asks the server',
      () async {
        server.plan = const FeastReadPlan(
          hasPlan: true,
          plan: {'tasks': <Object?>[]},
          spentUsd: 0.4,
        );
        await open(FeastPlanIntent.plan);
        expect(server.starts, isEmpty);
        expect(state(), isA<FeastPlanningReady>());
        await controller().open(FeastPlanIntent.planAgain);
        await pumpEventQueue();
        expect(server.starts.single.$2, FeastStartMode.planAgain);
      },
    );

    test('not caught up: it says it cannot plan offline, and starts '
        'nothing', () async {
      signals.caughtUp = false;
      await open(FeastPlanIntent.plan);
      expect((state() as FeastPlanningFailed).message, feastCannotPlanOffline);
      expect(server.starts, isEmpty);
    });

    test('caught up with no kitchen asks for it, then carries on', () async {
      kitchens.kitchen = null;
      await open(FeastPlanIntent.plan);
      expect(state(), isA<FeastPlanningKitchen>());
      expect(server.starts, isEmpty);
      await controller().kitchenSaved(HomeKitchen.firstGuess);
      await pumpEventQueue();
      expect(server.starts, hasLength(1));
    });

    test('a recipe gone from the Library, once caught up', () async {
      recipes.remove('r-gravy');
      await open(FeastPlanIntent.plan);
      final s = state() as FeastPlanningFailed;
      expect(s.message, startsWith('Gravy isn’t in the Library any more.'));
      expect(s.canTryAgain, isFalse);
      expect(server.starts, isEmpty);
    });

    test('a recipe that says no servings is named, and nothing '
        'starts', () async {
      recipes['r-gravy'] = recipes['r-gravy']!.copyWith(servingsBase: null);
      await open(FeastPlanIntent.plan);
      final s = state() as FeastPlanningFailed;
      expect(s.message, startsWith('Gravy doesn’t say how many it serves.'));
      expect(s.canTryAgain, isFalse);
      expect(server.starts, isEmpty);
    });

    test('*Start over* names the run it replaces', () async {
      server.run = _run(FeastRunStatus.notQuite, bestViolations: const []);
      await open();
      await controller().startOver();
      expect(server.starts.single.$2, FeastStartMode.startOver);
      expect(server.starts.single.$3, 'run-1');
    });
  });

  group('a cook’s word', () {
    test('an answer is sent once, shows as sending, and its question goes '
        'once the server has it', () async {
      server.run = _run(FeastRunStatus.asking, question: _oven);
      await open();
      final sending = controller().answer('All at 200°');
      expect(screen().send!.sending, isTrue);
      expect(screen().send!.label, 'All at 200°');
      await sending;
      await pumpEventQueue();
      expect(screen().send, isNull);
      expect((state() as FeastPlanningTimings).question, isNull);
      expect(server.replies.single.$2, FeastReplyKind.answer);
    });

    test('a failed send turns to *Couldn’t send*, and the same tap again is '
        'the same reply', () async {
      server.run = _run(FeastRunStatus.asking, question: _oven);
      await open();
      server.unreachable = true;
      await controller().answer('All at 200°');
      expect(screen().send!.sending, isFalse);
      final id = screen().send!.replyId;
      server.unreachable = false;
      await controller().answer('All at 200°');
      expect(server.replies.single.$1, id);
    });

    test('answered first elsewhere: it says who, and what', () async {
      server
        ..run = _run(FeastRunStatus.asking, question: _oven)
        ..replyAnswer = (_) =>
            const FeastReplyAnswered(by: _jun, answer: 'One after another');
      await open();
      controller().showing(_oven);
      await controller().answer('All at 200°');
      await pumpEventQueue();
      final s = state() as FeastPlanningTimings;
      expect(s.question, isNull);
      expect(
        s.answeredFirst,
        'Jun answered first: One after another. Claude is carrying on.',
      );
    });

    test(
      '*Stop planning* stays on the screen, which says who stopped it',
      () async {
        server.run = _run(FeastRunStatus.planning);
        await open();
        await controller().stop();
        server.run = _run(FeastRunStatus.stopped, stoppedBy: _ada);
        await controller().tryNow();
        final s = state() as FeastPlanningStopped;
        expect(s.by, startsWith('You stopped it at '));
        expect(s.spentUsd, closeTo(0.57, 1e-9));
        expect(server.replies.single.$2, FeastReplyKind.stop);
      },
    );

    test(
      'a word to a run that moved on sends nothing more and reads',
      () async {
        server
          ..run = _run(FeastRunStatus.capped)
          ..replyAnswer = (_) => const FeastReplyMoved('stopped');
        await open();
        final before = server.reads;
        await controller().allowMore();
        await pumpEventQueue();
        expect(screen().send, isNull);
        expect(server.reads, greaterThan(before));
      },
    );
  });
}
