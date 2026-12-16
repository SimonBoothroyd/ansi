/// The planning screen and its controller against a server played in
/// memory: a run asked for as the screen opens, its rows as the server moves
/// it, a cook's answer and the words for who gave it, the endings, and a
/// failure told in a sentence.
library;

import 'dart:async';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_planner.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_planning_controller.dart';
import 'package:ansi/features/feast/presentation/feast_planning_view.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
// Riverpod 3 keeps `Override` in the misc barrel.
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/forui_semantics.dart';
import '../../helpers/pump_app.dart';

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

/// The server, in memory: runs as the test writes them.
class _Runs implements FeastRunRepository {
  final runs = <FeastRun>[];
  final requests = <FeastRunRequest>[];
  final replies = <(FeastReplyKind, String?, String?, int?)>[];
  final _changed = StreamController<void>.broadcast();
  Error? startFails;

  FeastRun? get latest => runs.isEmpty ? null : runs.last;

  void put(FeastRun run) {
    final i = runs.indexWhere((r) => r.id == run.id);
    if (i < 0) {
      runs.add(run);
    } else {
      runs[i] = run;
    }
    _changed.add(null);
  }

  @override
  Stream<FeastRun?> watchLatest(String feastId) => Stream.multi((out) {
    out.add(latest);
    final sub = _changed.stream.listen((_) => out.add(latest));
    out.onCancel = sub.cancel;
  });

  @override
  Future<String> start(FeastRunRequest request) async {
    if (startFails case final Error e) throw e;
    requests.add(request);
    final id = 'run-${requests.length}';
    put(
      FeastRun(
        id: id,
        feastId: request.feastId,
        fingerprint: request.fingerprint,
        status: FeastRunStatus.queued,
        createdAt: DateTime.utc(2026, 12, 20, 10),
        requestedBy: _ada,
        requestedDevice: _here,
      ),
    );
    return id;
  }

  @override
  Future<void> reply(
    String runId,
    FeastReplyKind kind, {
    String? toolUseId,
    String? answer,
    int? round,
  }) async => replies.add((kind, toolUseId, answer, round));
}

FeastRun _as(
  FeastRun r,
  FeastRunStatus status, {
  FeastQuestion? question,
  List<FeastRunAnswer> answers = const [],
  List<String>? bestViolations,
  FeastRunError? error,
  String? requestedBy,
  String? requestedDevice,
  double spentUsd = 0,
  double capUsd = 5,
  int round = 1,
  List<FeastRunDish> dishes = const [],
}) => FeastRun(
  id: r.id,
  feastId: r.feastId,
  fingerprint: r.fingerprint,
  status: status,
  createdAt: r.createdAt,
  round: round,
  spentUsd: spentUsd,
  capUsd: capUsd,
  question: question,
  answers: answers,
  bestViolations: bestViolations,
  error: error,
  requestedBy: requestedBy ?? r.requestedBy,
  requestedDevice: requestedDevice ?? r.requestedDevice,
  startedAt: DateTime(2026, 12, 20, 11, 2),
  planningStartedAt: DateTime(2026, 12, 20, 11, 3),
  dishes: dishes,
);

const _oven = FeastQuestion(
  toolUseId: 'tu-1',
  topic: 'oven',
  question: 'One oven, two temperatures. What do you want to do?',
  options: [
    (label: 'All at 200°', description: 'Together.'),
    (label: 'One after another', description: 'Apart.'),
  ],
);

void main() {
  late _Feasts feasts;
  late _Kitchens kitchens;
  late _Runs runs;
  late Map<String, Recipe> recipes;
  late ProviderContainer container;

  List<Override> overrides() => [
    feastPlannerProvider.overrideWith(
      (ref) async => FeastPlanner(
        feasts: feasts,
        kitchens: kitchens,
        runs: runs,
        sources: FeastPlannerSources(
          recipe: (id) async => recipes[id],
          overrides: (_) async => const {},
          memberNames: () async => {_ada: 'Ada', _jun: 'Jun'},
        ),
        device: _here,
        memberId: _ada,
      ),
    ),
  ];

  setUp(() {
    feasts = _Feasts();
    kitchens = _Kitchens();
    runs = _Runs();
    recipes = {
      'r-roast': _recipe('r-roast', 'Nut Roast'),
      'r-gravy': _recipe('r-gravy', 'Gravy'),
    };
    container = ProviderContainer(overrides: overrides());
    addTearDown(container.dispose);
  });

  FeastPlanningController controller() =>
      container.read(feastPlanningControllerProvider(_feastId).notifier);
  FeastPlanningState state() =>
      container.read(feastPlanningControllerProvider(_feastId));

  Future<void> settle() => pumpEventQueue();

  Future<FeastRun> opened() async {
    await controller().begin();
    await settle();
    return runs.latest!;
  }

  test('with no kitchen, the kitchen is asked for and nothing else', () async {
    kitchens.kitchen = null;
    await controller().begin();
    expect(state(), isA<FeastPlanningKitchen>());
    expect(runs.requests, isEmpty);
  });

  test('opening asks the server once, with each dish’s recipe', () async {
    final run = await opened();
    expect(runs.requests, hasLength(1));
    final request = runs.requests.single;
    expect(request.feastId, _feastId);
    expect(request.dishes.map((d) => d.title), ['Nut Roast', 'Gravy']);
    expect(request.inputs['title'], 'Christmas dinner');
    expect(run.status, FeastRunStatus.queued);
    final s = state() as FeastPlanningRecipes;
    expect(s.rows.map((r) => r.progress), [
      FeastDishProgress.waiting,
      FeastDishProgress.waiting,
    ]);

    // Opened again, the run under way is followed, not asked for twice.
    container.invalidate(feastPlanningControllerProvider(_feastId));
    await controller().begin();
    await settle();
    expect(runs.requests, hasLength(1));
  });

  test(
    'the recipes as the server goes through them, and who started it',
    () async {
      final run = await opened();
      runs.put(
        _as(
          run,
          FeastRunStatus.recipes,
          dishes: const [
            FeastRunDish(
              idx: 0,
              title: 'Nut Roast',
              progress: FeastDishProgress.done,
              took: Duration(seconds: 40),
            ),
            FeastRunDish(
              idx: 1,
              title: 'Gravy',
              progress: FeastDishProgress.going,
            ),
          ],
        ),
      );
      await settle();
      final s = state() as FeastPlanningRecipes;
      expect(s.rows.first.took, const Duration(seconds: 40));
      expect(s.rows.last.progress, FeastDishProgress.going);
      expect(s.started, 'On this phone, 11:02');

      runs.put(
        _as(
          run,
          FeastRunStatus.recipes,
          requestedBy: _jun,
          requestedDevice: 'phone-b',
        ),
      );
      await settle();
      expect(
        (state() as FeastPlanningRecipes).started,
        'On Jun’s phone, 11:02',
      );
    },
  );

  test('a question, answered here: the reply names it, and the row says you '
      'chose', () async {
    final run = await opened();
    runs.put(_as(run, FeastRunStatus.asking, question: _oven));
    await settle();
    final asking = state() as FeastPlanningTimings;
    expect(asking.question?.toolUseId, 'tu-1');

    controller().showing(_oven);
    await controller().answer('All at 200°');
    expect(runs.replies.single, (
      FeastReplyKind.answer,
      'tu-1',
      'All at 200°',
      null,
    ));
    expect(
      (state() as FeastPlanningTimings).question,
      isNull,
      reason: 'the sheet does not come back while the answer goes up',
    );

    runs.put(
      _as(
        run,
        FeastRunStatus.planning,
        answers: const [
          FeastRunAnswer(
            toolUseId: 'tu-1',
            topic: 'oven',
            answer: 'All at 200°',
            memberId: _ada,
          ),
        ],
      ),
    );
    await settle();
    final after = state() as FeastPlanningTimings;
    expect(after.answers.single.who, 'you chose');
    expect(after.answeredBy, isNull);
  });

  test(
    'a question answered on another phone says whose answer it was',
    () async {
      final run = await opened();
      runs.put(_as(run, FeastRunStatus.asking, question: _oven));
      await settle();
      controller().showing(_oven);
      runs.put(
        _as(
          run,
          FeastRunStatus.planning,
          answers: const [
            FeastRunAnswer(
              toolUseId: 'tu-1',
              topic: 'oven',
              answer: 'One after another',
              memberId: _jun,
            ),
          ],
        ),
      );
      await settle();
      final s = state() as FeastPlanningTimings;
      expect(s.question, isNull);
      expect(s.answeredBy, 'Jun');
      expect(s.answers.single.who, 'Jun chose');
      expect(runs.replies, isEmpty);
    },
  );

  test('ready shows the plan the server kept on the feast', () async {
    final run = await opened();
    feasts.record = FeastPlanRecord(
      feastId: _feastId,
      plan: const {'tasks': <Object?>[]},
      setup: const {},
      fingerprint: run.fingerprint,
      spentUsd: 0.42,
    );
    runs.put(_as(run, FeastRunStatus.ready, spentUsd: 0.42));
    await settle();
    final s = state() as FeastPlanningReady;
    expect(s.spentUsd, closeTo(0.42, 1e-9));

    // Opened again with the plan current: nothing is asked for.
    container.invalidate(feastPlanningControllerProvider(_feastId));
    await controller().begin();
    await settle();
    expect(runs.requests, hasLength(1));
    expect(state(), isA<FeastPlanningReady>());
  });

  test('not quite there: Keep planning names its round, Use it as it is and '
      'Stop are replies', () async {
    final run = await opened();
    runs.put(
      _as(
        run,
        FeastRunStatus.notQuite,
        bestViolations: const ['Two jobs at 13:50 for one cook.'],
        spentUsd: 0.8,
        round: 2,
      ),
    );
    await settle();
    final s = state() as FeastPlanningNotQuite;
    expect(s.clashes, ['Two jobs at 13:50 for one cook.']);
    expect(s.canKeepPlanning, isTrue);
    expect(s.capped, isFalse);
    expect(s.hasBestGo, isTrue);
    await controller().keepPlanning();
    await controller().useAsItIs();
    expect(
      [for (final r in runs.replies) (r.$1, r.$4)],
      [(FeastReplyKind.keepPlanning, 2), (FeastReplyKind.useAsIs, null)],
    );

    runs.put(_as(run, FeastRunStatus.notQuite, round: feastMaxRounds));
    await settle();
    final last = state() as FeastPlanningNotQuite;
    expect(last.canKeepPlanning, isFalse);
    expect(last.hasBestGo, isFalse, reason: 'no best go, no Use it as it is');
  });

  test(r'at the cap: Allow another $5', () async {
    final run = await opened();
    runs.put(
      _as(
        run,
        FeastRunStatus.capped,
        bestViolations: const ['A clash.'],
        spentUsd: 5,
      ),
    );
    await settle();
    final s = state() as FeastPlanningNotQuite;
    expect(s.capped, isTrue);
    expect(s.capUsd, 5);
    await controller().allowMore();
    expect(runs.replies.single.$1, FeastReplyKind.allowMore);
  });

  test('a cook’s stop ends it; Start over asks again', () async {
    final run = await opened();
    runs.put(_as(run, FeastRunStatus.stopped));
    await settle();
    expect(state(), isA<FeastPlanningStopped>());
    await controller().startOver();
    await settle();
    expect(runs.requests, hasLength(2));
    expect(state(), isA<FeastPlanningRecipes>());
  });

  test('the server’s failure is its sentence alone; Try again carries the '
      'same run on', () async {
    final run = await opened();
    runs.put(
      _as(
        run,
        FeastRunStatus.stopped,
        error: const FeastRunError('Couldn’t reach Claude.', code: 'busy'),
      ),
    );
    await settle();
    final s = state() as FeastPlanningFailed;
    expect(s.message, 'Couldn’t reach Claude.');
    expect(s.canTryAgain, isTrue);
    expect('${s.error}', 'Couldn’t reach Claude. (feast-plan: busy)');
    await controller().tryAgain();
    expect(runs.replies.single.$1, FeastReplyKind.tryAgain);
    expect(runs.requests, hasLength(1));
  });

  test('a failure on this phone never shows a class name', () async {
    runs.startFails = StateError('Bad state: the database is closed');
    await controller().begin();
    final s = state() as FeastPlanningFailed;
    expect(s.message, feastPhoneFailure);
    expect(s.message, isNot(contains('Error')));
    expect(s.message, isNot(contains('Exception')));
    expect(s.error, isA<StateError>(), reason: 'kept for Copy details');
  });

  test('a dish gone from the Library cannot be tried again', () async {
    recipes.remove('r-gravy');
    await controller().begin();
    final s = state() as FeastPlanningFailed;
    expect(s.message, startsWith('Gravy isn’t in the Library any more.'));
    expect(s.canTryAgain, isFalse);
    expect(runs.requests, isEmpty);
  });

  group('the screen', () {
    Future<FeastRun> pumpScreen(WidgetTester tester) async {
      filterForuiSemanticsAssertions();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1400);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        routedHost(
          initial: '/planning',
          routes: {
            '/week': (_, _) => const Text('the week'),
            '/planning': (_, _) =>
                const Material(child: FeastPlanningView(feastId: _feastId)),
          },
          overrides: overrides(),
        ),
      );
      await _settle(tester);
      return runs.latest!;
    }

    Future<void> show(WidgetTester tester, FeastRun run) async {
      runs.put(run);
      await _settle(tester);
    }

    testWidgets('a wait says it is fine to lock the phone, and Stop planning '
        'stops it', (tester) async {
      final run = await pumpScreen(tester);
      await show(tester, _as(run, FeastRunStatus.recipes));
      expect(find.text('Going through the recipes'), findsOneWidget);
      expect(find.text(feastSafeToLock), findsOneWidget);
      expect(find.text('On this phone, 11:02'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('feast-stop-planning')));
      await _settle(tester);
      expect(runs.replies.single.$1, FeastReplyKind.stop);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('the week'), findsOneWidget, reason: 'and leaves');
    });

    testWidgets('the server’s failure shows as its sentence, never a class '
        'or a code', (tester) async {
      final run = await pumpScreen(tester);
      await show(
        tester,
        _as(
          run,
          FeastRunStatus.stopped,
          error: const FeastRunError(
            'The connection to the feast planner dropped.',
            code: 'unreachable',
          ),
        ),
      );
      expect(find.text('Couldn’t plan the feast.'), findsOneWidget);
      expect(
        find.text('The connection to the feast planner dropped.'),
        findsOneWidget,
      );
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.textContaining('Failure'), findsNothing);
      expect(find.textContaining('unreachable'), findsNothing);
      expect(find.byKey(const ValueKey('feast-try-again')), findsOneWidget);
    });

    testWidgets(r'at the cap: what it spent, and Allow another $5', (
      tester,
    ) async {
      final run = await pumpScreen(tester);
      await show(
        tester,
        _as(
          run,
          FeastRunStatus.capped,
          bestViolations: const ['Two jobs at 13:50 for one cook.'],
          spentUsd: 5,
        ),
      );
      expect(
        find.textContaining(r'Claude has spent $5.00 on this feast'),
        findsOneWidget,
      );
      expect(find.text(r'Allow another $5'), findsOneWidget);
      expect(
        find.text(r'Claude carries on from here, up to $10 for this feast.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('feast-use-as-is')), findsOneWidget);
      expect(find.byKey(const ValueKey('feast-keep-planning')), findsNothing);
    });
  });
}

/// Lets the controller's reads finish outside the test's fake clock, then
/// draws.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(pumpEventQueue);
  await tester.pump();
  await tester.pump();
}
