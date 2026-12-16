/// Planning a feast end to end against a scripted function: the recipes
/// gone through, a clash asked and answered, a check that fails and one
/// that passes, the plan saved; the round's limit and Keep planning; Start
/// over; Use it as it is; a restart mid-question; the kitchen asked once;
/// another phone planning; and the spend summed and priced.
library;

import 'dart:convert';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_breakdown_repository.dart';
import 'package:ansi/features/feast/domain/feast_breakdowns.dart';
import 'package:ansi/features/feast/domain/feast_collation.dart';
import 'package:ansi/features/feast/domain/feast_planner.dart';
import 'package:ansi/features/feast/domain/feast_relay.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_spend.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_planning_controller.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

const _feastId = 'f-1';

final _feast = Feast(
  id: _feastId,
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60,
  eaterIds: const ['m-ada'],
  guests: 3,
  cooks: const [FeastMemberCook('m-ada')],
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

final _recipes = {
  'r-roast': _recipe('r-roast', 'Nut Roast'),
  'r-gravy': _recipe('r-gravy', 'Gravy'),
};

class _Feasts implements FeastRepository {
  Feast? feast = _feast;
  FeastPlanRecord? record;
  final saved = <Map<String, Object?>>[];

  @override
  Future<Feast?> loadFeast(String feastId) async => feast;

  @override
  Future<FeastPlanRecord?> loadPlan(String feastId) async => record;

  @override
  Future<void> savePlan(
    String feastId, {
    required Map<String, Object?> plan,
    required Map<String, Object?> setup,
    required String fingerprint,
    required double spentUsd,
    List<Map<String, Object?>>? clashes,
    String? plannedBy,
  }) async {
    saved.add({
      'plan': plan,
      'fingerprint': fingerprint,
      'spent': spentUsd,
      'clashes': clashes,
      'by': plannedBy,
    });
    record = FeastPlanRecord(
      feastId: feastId,
      plan: plan,
      setup: setup,
      fingerprint: fingerprint,
      clashes: clashes,
      spentUsd: spentUsd,
    );
  }

  @override
  Future<void> markUnderWay(
    String feastId, {
    required String memberId,
    required String device,
  }) async {
    record = FeastPlanRecord(
      feastId: feastId,
      plan: record?.plan,
      setup: record?.setup,
      fingerprint: record?.fingerprint,
      spentUsd: record?.spentUsd,
      underWay: (
        memberId: memberId,
        device: device,
        startedAt: DateTime(2026, 12, 25),
      ),
    );
  }

  @override
  Future<void> clearUnderWay(String feastId) async {
    final r = record;
    if (r == null) return;
    record = FeastPlanRecord(
      feastId: feastId,
      plan: r.plan,
      setup: r.setup,
      fingerprint: r.fingerprint,
      spentUsd: r.spentUsd,
    );
  }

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

class _Cache implements FeastBreakdownRepository {
  final rows = <String, Map<String, Object?>>{};

  @override
  Future<Map<String, Object?>?> find(String key) async => rows[key];

  @override
  Future<void> store(FeastBreakdownEntry entry) async =>
      rows.putIfAbsent(entry.key, () => entry.breakdown);
}

class _Store implements FeastConversationStore {
  final kept = <String, String>{};

  @override
  Future<FeastConversation?> load(String feastId) async {
    final json = kept[feastId];
    return json == null
        ? null
        : FeastConversation.fromJson(jsonDecode(json) as Map<String, Object?>);
  }

  @override
  Future<void> save(String feastId, FeastConversation c) async =>
      kept[feastId] = jsonEncode(c.toJson());

  @override
  Future<void> clear(String feastId) async => kept.remove(feastId);
}

typedef _Turn =
    FeastCollateReply Function(List<Map<String, Object?>> messages, int round);

/// The function, scripted: each collation call takes the next turn.
class _Relay implements FeastRelay {
  final turns = <_Turn>[];
  final rounds = <int>[];
  final sent = <List<Map<String, Object?>>>[];
  int breakdowns = 0;

  static const usage = {'input_tokens': 1000, 'output_tokens': 100};

  @override
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe) async {
    breakdowns++;
    return (
      breakdown: {
        'dish': recipe['dish'],
        'tasks': [
          {
            'id': '${recipe['dish']}-1',
            'label': 'Make it',
            'kind': 'hands',
            'minutes_low': 5,
            'minutes_high': 10,
            'place': 'none',
            'temp_c': null,
            'after': <String>[],
            'sources': recipe['required_sources'],
            'holds_minutes': 30,
            'prep': false,
            'timer': null,
          },
        ],
      },
      stopReason: 'end_turn',
      usage: usage,
    );
  }

  @override
  Future<FeastCollateReply> collate(
    List<Map<String, Object?>> messages, {
    required int round,
  }) async {
    rounds.add(round);
    sent.add([for (final m in messages) Map.of(m)]);
    if (turns.isEmpty) throw StateError('no turn scripted');
    return turns.removeAt(0)(messages, round);
  }
}

FeastCollateReply _call(String name, String id, Map<String, Object?> input) => (
  content: [
    {'type': 'tool_use', 'id': id, 'name': name, 'input': input},
  ],
  stopReason: 'tool_use',
  usage: _Relay.usage,
);

_Turn _say(FeastCollateReply reply) =>
    (_, _) => reply;

_Turn _throw(FeastException e) =>
    (_, _) => throw e;

const _capped = FeastException('used up', code: 'turn_cap');

/// The setup's work, read back from the first turn the app sent.
Map<String, Object?> _setupSent(_Relay relay) =>
    (jsonDecode(relay.sent.first.first['content']! as String)
            as Map<String, Object?>)['setup']!
        as Map<String, Object?>;

/// A plan that passes: each dish one job for Ada, back to back to the table.
Map<String, Object?> _goodPlan(_Relay relay) {
  final sources = (_setupSent(relay)['required_sources']! as List)
      .cast<String>();
  List<String> of(String dish) => [
    for (final s in sources)
      if (s.contains(dish) || s.contains('l-r-$dish')) s,
  ];
  return {
    'tasks': [
      {
        'id': 'nut-roast-1',
        'dish': 'nut-roast',
        'label': 'Make the roast',
        'kind': 'hands',
        'start': '13:40',
        'minutes': 10,
        'cook': 'm-ada',
        'holds_minutes': 30,
        'sources': [...of('nut-roast'), 'line:l-r-roast'],
      },
      {
        'id': 'gravy-1',
        'dish': 'gravy',
        'label': 'Make the gravy',
        'kind': 'hands',
        'start': '13:50',
        'minutes': 10,
        'cook': 'm-ada',
        'holds_minutes': 30,
        'sources': [...of('gravy'), 'line:l-r-gravy'],
      },
    ],
  };
}

/// A plan that reads but clashes: both jobs at once for one cook.
Map<String, Object?> _clashing(_Relay relay) {
  final plan = _goodPlan(relay);
  final tasks = (plan['tasks']! as List).cast<Map<String, Object?>>();
  tasks.first['start'] = '13:50';
  return plan;
}

const _ovenQuestion = {
  'topic': 'oven',
  'question': 'One oven, two temperatures. What do you want to do?',
  'options': [
    {'label': 'All at 200°', 'description': 'Everything goes in together.'},
    {'label': 'One after another', 'description': 'Each at its own.'},
  ],
};

void main() {
  late _Feasts feasts;
  late _Kitchens kitchens;
  late _Cache cache;
  late _Store store;
  late _Relay relay;

  setUp(() {
    feasts = _Feasts();
    kitchens = _Kitchens();
    cache = _Cache();
    store = _Store();
    relay = _Relay();
  });

  ProviderContainer open({String device = 'phone-a'}) {
    final planner = FeastPlanner(
      feasts: feasts,
      kitchens: kitchens,
      breakdowns: FeastBreakdowns(cache: cache, relay: relay),
      store: store,
      relay: relay,
      sources: FeastPlannerSources(
        recipe: (id) async => _recipes[id],
        overrides: (_) async => const {},
        memberNames: () async => {'m-ada': 'Ada'},
      ),
      device: device,
      memberId: 'm-ada',
    );
    final container = ProviderContainer(
      overrides: [feastPlannerProvider.overrideWith((ref) async => planner)],
    );
    addTearDown(container.dispose);
    return container;
  }

  FeastPlanningController controllerOf(ProviderContainer c) =>
      c.read(feastPlanningControllerProvider(_feastId).notifier);

  FeastPlanningState stateOf(ProviderContainer c) =>
      c.read(feastPlanningControllerProvider(_feastId));

  test('a clash asked and answered, a failed check, then saved', () async {
    relay.turns.addAll([
      _say(_call('ask_cook', 'q1', _ovenQuestion)),
      (messages, _) {
        // The answer goes back as the tool's result, and nothing else.
        final result =
            (messages.last['content']! as List).single as Map<String, Object?>;
        expect(result['tool_use_id'], 'q1');
        expect(jsonDecode(result['content']! as String), {
          'answer': 'All at 200°',
        });
        return _call('check_plan', 'c1', {'plan': _clashing(relay)});
      },
      (messages, _) {
        final result =
            (messages.last['content']! as List).single as Map<String, Object?>;
        final said = jsonDecode(result['content']! as String) as Map;
        expect(said['ok'], isFalse);
        expect(said['violations'], isNotEmpty);
        return _call('submit_plan', 's1', {'plan': _goodPlan(relay)});
      },
    ]);
    final c = open();
    await controllerOf(c).begin();

    final asking = stateOf(c);
    expect(asking, isA<FeastPlanningTimings>());
    expect((asking as FeastPlanningTimings).question?.topic, 'oven');
    expect(relay.breakdowns, 2);
    expect(feasts.record?.underWay?.device, 'phone-a');

    await controllerOf(c).answer('All at 200°');
    final ready = stateOf(c);
    expect(ready, isA<FeastPlanningReady>());
    ready as FeastPlanningReady;
    expect(ready.sorted, 1);
    expect(relay.rounds, [1, 1, 1]);

    final saved = feasts.saved.single;
    expect(saved['plan'], _goodPlan(relay));
    expect(saved['clashes'], isNull);
    expect(saved['by'], 'm-ada');
    expect(feasts.record?.underWay, isNull);
    // Two breakdowns and three turns, each 1000 in and 100 out.
    final one = feastUsageUsd(_Relay.usage);
    expect(saved['spent'], closeTo(5 * one, 1e-12));
    expect(ready.spentUsd, closeTo(5 * one, 1e-12));
    expect(store.kept, isEmpty, reason: 'done with on this phone');
  });

  test('the first turn is the setup and breakdowns, timers left out', () async {
    relay.turns.add(_say(_call('ask_cook', 'q1', _ovenQuestion)));
    final c = open();
    await controllerOf(c).begin();
    final turn =
        jsonDecode(relay.sent.first.single['content']! as String)
            as Map<String, Object?>;
    expect(turn.keys, ['title', 'day', 'servings', 'setup', 'breakdowns']);
    expect(turn['day'], '2026-12-25');
    expect(turn['servings'], 4);
    final setup = turn['setup']! as Map<String, Object?>;
    expect(setup['cooks'], [
      {'id': 'm-ada', 'name': 'Ada'},
    ]);
    expect(setup['kitchen'], {
      'ovens': [
        {'id': 'oven', 'name': 'the oven, 2 shelves', 'shelves': 2},
      ],
      'hob_rings': 4,
    });
    expect(setup.containsKey('timers'), isFalse);
    expect(turn['breakdowns'], hasLength(2));
  });

  test('at the limit: Keep planning sends the next round', () async {
    relay.turns.addAll([
      (_, _) => _call('check_plan', 'c1', {'plan': _clashing(relay)}),
      _throw(_capped),
      (_, _) => _call('submit_plan', 's1', {'plan': _goodPlan(relay)}),
    ]);
    final c = open();
    await controllerOf(c).begin();
    final limit = stateOf(c);
    expect(limit, isA<FeastPlanningNotQuite>());
    limit as FeastPlanningNotQuite;
    expect(limit.canKeepPlanning, isTrue);
    expect(limit.clashes, isNotEmpty);

    await controllerOf(c).keepPlanning();
    expect(relay.rounds, [1, 1, 2]);
    expect(stateOf(c), isA<FeastPlanningReady>());
  });

  test('no Keep planning after the last round', () async {
    relay.turns.addAll([
      (_, _) => _call('check_plan', 'c1', {'plan': _clashing(relay)}),
      for (var i = 0; i < feastMaxRounds; i++) _throw(_capped),
    ]);
    final c = open();
    await controllerOf(c).begin();
    for (var i = 1; i < feastMaxRounds; i++) {
      expect((stateOf(c) as FeastPlanningNotQuite).canKeepPlanning, isTrue);
      await controllerOf(c).keepPlanning();
    }
    expect(relay.rounds.last, feastMaxRounds);
    expect((stateOf(c) as FeastPlanningNotQuite).canKeepPlanning, isFalse);
    final calls = relay.rounds.length;
    await controllerOf(c).keepPlanning();
    expect(relay.rounds, hasLength(calls), reason: 'round 11 is never sent');
  });

  test('Start over: the first turn alone, round 1, the spend kept', () async {
    relay.turns.addAll([
      (_, _) => _call('check_plan', 'c1', {'plan': _clashing(relay)}),
      _throw(_capped),
      _say(_call('ask_cook', 'q1', _ovenQuestion)),
    ]);
    final c = open();
    await controllerOf(c).begin();
    final before = (stateOf(c) as FeastPlanningNotQuite).spentUsd;
    await controllerOf(c).startAgain();
    expect(relay.sent.last, hasLength(1));
    expect(relay.rounds.last, 1);
    expect(relay.breakdowns, 2, reason: 'the recipes are not gone through');
    final kept = await store.load(_feastId);
    expect(
      kept!.spentUsd,
      closeTo(before + feastUsageUsd(_Relay.usage), 1e-12),
    );
  });

  test('Use it as it is saves the best go with its clashes', () async {
    relay.turns.addAll([
      (_, _) => _call('check_plan', 'c1', {'plan': _clashing(relay)}),
      _throw(_capped),
    ]);
    final c = open();
    await controllerOf(c).begin();
    await controllerOf(c).useAsItIs();
    final saved = feasts.saved.single;
    expect(saved['plan'], _clashing(relay));
    expect(saved['clashes'], isNotEmpty);
    expect((stateOf(c) as FeastPlanningReady).kept, greaterThan(0));
  });

  test('a restart mid-question asks it again without a call', () async {
    relay.turns.add(_say(_call('ask_cook', 'q1', _ovenQuestion)));
    await controllerOf(open()).begin();
    final calls = relay.rounds.length;

    final again = open();
    await controllerOf(again).begin();
    final s = stateOf(again);
    expect(s, isA<FeastPlanningTimings>());
    expect((s as FeastPlanningTimings).question?.question, startsWith('One'));
    expect(relay.rounds, hasLength(calls));
    expect(relay.breakdowns, 2);
  });

  test('too long keeps the conversation; Try again carries on', () async {
    relay.turns.addAll([
      _throw(const FeastException('still working', code: feastTooLong)),
      (_, _) => _call('submit_plan', 's1', {'plan': _goodPlan(relay)}),
    ]);
    final c = open();
    await controllerOf(c).begin();
    expect(stateOf(c), isA<FeastPlanningTooLong>());
    await controllerOf(c).tryAgain();
    expect(stateOf(c), isA<FeastPlanningReady>());
    expect(relay.sent.last, hasLength(1));
  });

  test('a key problem is said in the key’s words', () async {
    relay.turns.add(
      _throw(
        const FeastException(
          'Your household’s Claude key is out of credit.',
          code: 'no_credit',
        ),
      ),
    );
    final c = open();
    await controllerOf(c).begin();
    final s = stateOf(c) as FeastPlanningFailed;
    expect(s.message, contains('out of credit'));
  });

  test('the kitchen is asked before anything is paid for', () async {
    kitchens.kitchen = null;
    relay.turns.add(_say(_call('ask_cook', 'q1', _ovenQuestion)));
    final c = open();
    await controllerOf(c).begin();
    expect(stateOf(c), isA<FeastPlanningKitchen>());
    expect(relay.breakdowns, 0);
    await controllerOf(c).kitchenSaved(HomeKitchen.firstGuess);
    expect(kitchens.kitchen, HomeKitchen.firstGuess);
    expect(stateOf(c), isA<FeastPlanningTimings>());
  });

  test('planning on another phone, and Start over here', () async {
    await feasts.markUnderWay(_feastId, memberId: 'm-jun', device: 'phone-b');
    relay.turns.add(_say(_call('ask_cook', 'q1', _ovenQuestion)));
    final c = open();
    await controllerOf(c).begin();
    expect(stateOf(c), isA<FeastPlanningElsewhere>());
    expect(relay.breakdowns, 0);
    await controllerOf(c).begin(here: true);
    expect(stateOf(c), isA<FeastPlanningTimings>());
    expect(feasts.record?.underWay?.device, 'phone-a');
  });
}
