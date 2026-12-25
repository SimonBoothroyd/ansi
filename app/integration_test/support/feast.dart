/// Driving a feast on a device: the recipes it is made of, the plans the
/// scripted function answers with, and the doors that differ between the
/// phone's Week and the wide one.
///
/// The recipes are synthetic, made of the seed vocabulary, so nothing in this
/// file comes from anyone's own cookbook. The plans are built from the first
/// turn the app sent, the way the model would read it, so the passing one is
/// held to the real Dart checker and genuinely passes.
library;

import 'dart:convert';

import 'package:ansi/core/units/units.dart' show Unit, g, pieces, tbsp;
import 'package:ansi/features/feast/data/feast_providers.dart'
    show feastUploadsOf;
import 'package:ansi/features/feast/data/feast_saver_impl.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/planning/presentation/week_view.dart'
    show WeekView;
import 'package:ansi/features/recipes/data/recipe_repository_impl.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:powersync/powersync.dart' hide Column;
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:uuid/uuid.dart';

import 'drive.dart';
import 'week.dart';

const _uuid = Uuid();

/// One seeded dish: its recipe id, its title and its lines by ingredient.
typedef FeastDishSeed = ({String id, String title, Map<String, String> lines});

/// Writes the four recipes the feast is made of, through the real recipe
/// repository, filed in the household's default book. Steps say no times, so
/// no recipe carries a timer the plan would have to run out.
Future<List<FeastDishSeed>> seedFeastRecipes(
  PowerSyncDatabase db, {
  required String householdId,
}) async {
  Future<String> ingredient(String name) async =>
      (await db.get(
            'SELECT id FROM ingredient WHERE canonical_name = ? '
            'AND deleted_at IS NULL',
            [name],
          ))['id']
          as String;
  final book = await db.get(
    'SELECT id FROM book WHERE deleted_at IS NULL '
    'ORDER BY sort_order, created_at LIMIT 1',
  );
  final repo = SqliteRecipeRepository(db, householdId: householdId);
  final seeds = <FeastDishSeed>[];
  Future<void> recipe(
    String title,
    double serves,
    List<(String, double, Unit, String?)> items,
    List<String> steps,
  ) async {
    final lines = <String, String>{};
    final group = <LineItem>[];
    for (final (name, quantity, unit, note) in items) {
      final id = _uuid.v4();
      lines[name] = id;
      group.add(
        LineItem(
          id: id,
          ingredientId: await ingredient(name),
          ingredientName: name,
          unit: unit,
          quantity: quantity,
          note: note,
        ),
      );
    }
    final id = _uuid.v4();
    await repo.saveRecipe(
      Recipe(
        id: id,
        title: title,
        servingsBase: serves,
        keepsForDays: 3,
        bookId: book['id'] as String,
        steps: steps,
        groups: [IngredientGroup(id: _uuid.v4(), items: group)],
      ),
    );
    seeds.add((id: id, title: title, lines: lines));
  }

  await recipe(
    'Nut Roast',
    6,
    [
      ('Almonds', 250, g, 'roughly chopped'),
      ('Onion', 1, pieces, 'finely chopped'),
      ('Olive Oil', 2, tbsp, null),
    ],
    [
      'Soften the onion in the oil.',
      'Stir in the nuts, press into a tin and bake until firm.',
    ],
  );
  await recipe(
    'Rosemary Roasties',
    4,
    [
      ('Olive Oil', 3, tbsp, null),
      ('Rosemary', 2, pieces, null),
      ('Garlic', 4, pieces, 'bashed'),
    ],
    [
      'Parboil the potatoes and rough them up.',
      'Roast with the oil, rosemary and garlic until crisp.',
    ],
  );
  await recipe(
    'Sage & Onion Stuffing',
    4,
    [('Onion', 2, pieces, 'finely chopped'), ('Olive Oil', 1, tbsp, null)],
    ['Cook the onion until soft.', 'Mix, shape into balls and bake.'],
  );
  await recipe(
    'Onion Gravy',
    4,
    [('Onion', 2, pieces, 'thinly sliced'), ('Olive Oil', 1, tbsp, null)],
    ['Cook the onions slowly until deep brown.', 'Add stock and simmer.'],
  );
  return seeds;
}

/// Saves [draft] as a new feast through the server's `feast_save`, as the
/// form does (this device's queued writes first), and returns once it has
/// come down to [db].
Future<String> saveFeastOnServer(
  PowerSyncDatabase db, {
  required String householdId,
  required DateTime weekStart,
  required int dayOfWeek,
  required FeastDraft draft,
}) async {
  final id = const Uuid().v4();
  await RemoteFeastSaver.supabase(
    Supabase.instance.client,
    db: db,
    householdId: householdId,
    uploads: (within) => feastUploadsOf(db, within),
  ).save(feastId: id, weekStart: weekStart, dayOfWeek: dayOfWeek, draft: draft);
  return id;
}

/// The collation's first user turn, read back from [messages].
Map<String, Object?> feastFirstTurn(List<Map<String, Object?>> messages) =>
    jsonDecode(messages.first['content']! as String) as Map<String, Object?>;

/// The cook's answer the app sent back as [messages]'s last tool result.
String feastAnswerIn(List<Map<String, Object?>> messages) {
  final result =
      (messages.last['content']! as List).single as Map<String, Object?>;
  return (jsonDecode(result['content']! as String) as Map)['answer'] as String;
}

/// What the app said of a `check_plan`, from [messages]'s last tool result.
Map<String, Object?> feastCheckIn(List<Map<String, Object?>> messages) {
  final result =
      (messages.last['content']! as List).single as Map<String, Object?>;
  return jsonDecode(result['content']! as String) as Map<String, Object?>;
}

/// A plan for the feast [turn] describes that passes every rule, worded as a
/// real plan reads: the dry prep first, grouped across dishes; the nut
/// roast and the roasties in the first oven at 190°C on timers, the
/// stuffing in the second at 160°C (the oven question's answer); the gravy
/// on the hob; never more than two jobs needing hands at once; and every hot
/// dish off the heat at serving, the nut roast's turning out aside. The
/// timers are the plan's own (the seeded recipes give none for the checker
/// to hold them to), so the timeline has some to run. The plan reads the
/// dishes in the order [seedFeastRecipes] writes them.
Map<String, Object?> feastPassingPlan(
  Map<String, Object?> turn, {
  required int holdsMinutes,
}) {
  final setup = turn['setup']! as Map<String, Object?>;
  final serve = parseClock(setup['serve_at']! as String);
  final cooks = setup['cooks']! as int;
  final kitchen = setup['kitchen']! as Map<String, Object?>;
  final ovens = [
    for (final o in kitchen['ovens']! as List) (o as Map)['id'] as String,
  ];
  final breakdowns = [
    for (final b in turn['breakdowns']! as List) b as Map<String, Object?>,
  ];
  if (cooks != 2 || ovens.length < 2 || breakdowns.length != 4) {
    throw StateError('the smoke plans four dishes, two cooks, two ovens');
  }

  // Each dish's id, and the recipe work its one breakdown task covers.
  final dish = [for (final b in breakdowns) b['dish']! as String];
  List<String> sourcesOf(int i, String kind) => [
    for (final s
        in ((breakdowns[i]['tasks']! as List).first as Map)['sources']! as List)
      if ((s as String).startsWith('$kind:')) s,
  ];
  final lines = [for (var i = 0; i < 4; i++) sourcesOf(i, 'line')];
  final steps = [for (var i = 0; i < 4; i++) sourcesOf(i, 'step')];
  const nut = 0;
  const roasties = 1;
  const stuffing = 2;
  const gravy = 3;

  String at(int minutesBefore) => formatClock(serve - minutesBefore);
  Map<String, Object?> oven(int which, int shelf, int tempC) => {
    'oven': ovens[which],
    'shelf': shelf,
    'temp_c': tempC,
  };
  Map<String, Object?> timer(int minutes) => {
    'low_seconds': minutes * 60,
    'high_seconds': minutes * 60,
  };
  final tasks = <Map<String, Object?>>[];
  void job(
    String id,
    int of,
    String label, {
    required int before,
    required int minutes,
    required List<String> sources,
    bool hands = false,
    Map<String, Object?>? station,
    List<String> after = const [],
    int? timerMinutes,
  }) => tasks.add({
    'id': id,
    'dish': dish[of],
    'label': label,
    'kind': hands ? 'hands' : 'passive',
    'start': at(before),
    'minutes': minutes,
    'station': ?station,
    if (after.isNotEmpty) 'after': after,
    'holds_minutes': holdsMinutes,
    'sources': sources,
    if (timerMinutes != null) 'timer': timer(timerMinutes),
  });

  // The dry prep, before the first pan goes on.
  job(
    'nut-chop',
    nut,
    'Chop the almonds and onion for the nut roast',
    before: 105,
    minutes: 15,
    hands: true,
    sources: lines[nut],
  );
  job(
    'onions-prep',
    stuffing,
    'Slice the onions for the stuffing and the gravy, bash the garlic',
    before: 105,
    minutes: 15,
    hands: true,
    sources: [...lines[stuffing], ...lines[gravy], ...lines[roasties]],
  );
  // The nut roast.
  job(
    'nut-soften',
    nut,
    'Soften the onion, press the nut roast into its tin',
    before: 90,
    minutes: 15,
    hands: true,
    station: {'hob': 1},
    after: ['nut-chop'],
    sources: [steps[nut].first],
  );
  job(
    'nut-roast',
    nut,
    'Roast the nut roast',
    before: 70,
    minutes: 60,
    station: oven(0, 1, 190),
    after: ['nut-soften'],
    sources: [steps[nut].last],
    timerMinutes: 60,
  );
  job(
    'nut-turn-out',
    nut,
    'Turn out the nut roast and slice it',
    before: 10,
    minutes: 10,
    hands: true,
    after: ['nut-roast'],
    sources: [steps[nut].last],
  );
  // The stuffing, in the second oven.
  job(
    'stuffing-onion',
    stuffing,
    'Cook the onion for the stuffing until soft',
    before: 65,
    minutes: 15,
    hands: true,
    station: {'hob': 2},
    after: ['onions-prep'],
    sources: [steps[stuffing].first],
  );
  job(
    'stuffing-balls',
    stuffing,
    'Mix the stuffing and roll it into balls',
    before: 50,
    minutes: 10,
    hands: true,
    after: ['stuffing-onion'],
    sources: [steps[stuffing].last],
  );
  job(
    'stuffing-bake',
    stuffing,
    'Bake the stuffing balls',
    before: 40,
    minutes: 40,
    station: oven(1, 1, 160),
    after: ['stuffing-balls'],
    sources: [steps[stuffing].last],
    timerMinutes: 40,
  );
  // The roasties, beside the nut roast.
  job(
    'roasties-parboil',
    roasties,
    'Par-boil the potatoes and rough them up',
    before: 60,
    minutes: 15,
    hands: true,
    station: {'hob': 1},
    sources: [steps[roasties].first],
  );
  job(
    'roasties-roast',
    roasties,
    'Roast the roasties with the rosemary and garlic',
    before: 40,
    minutes: 40,
    station: oven(0, 2, 190),
    after: ['roasties-parboil', 'onions-prep'],
    sources: [steps[roasties].last],
    timerMinutes: 40,
  );
  // The gravy, last on the hob.
  job(
    'gravy-onions',
    gravy,
    'Brown the onions for the gravy, slowly',
    before: 45,
    minutes: 25,
    hands: true,
    station: {'hob': 2},
    after: ['onions-prep'],
    sources: [steps[gravy].first],
  );
  job(
    'gravy-simmer',
    gravy,
    'Add the stock and simmer the gravy',
    before: 20,
    minutes: 20,
    hands: true,
    station: {'hob': 2},
    after: ['gravy-onions'],
    sources: [steps[gravy].last],
  );
  return {'tasks': tasks};
}

/// [feastPassingPlan] broken twice over: the nut roast comes out two and a
/// half hours before anyone eats, and the par-boiling starts with both
/// lots of chopping, three jobs for two cooks.
Map<String, Object?> feastClashingPlan(
  Map<String, Object?> turn, {
  required int holdsMinutes,
}) {
  final plan = feastPassingPlan(turn, holdsMinutes: holdsMinutes);
  final tasks = {
    for (final t in (plan['tasks']! as List).cast<Map<String, Object?>>())
      t['id']! as String: t,
  };
  final serve = parseClock((turn['setup']! as Map)['serve_at']! as String);
  tasks['nut-roast']!['start'] = formatClock(serve - 150);
  tasks['roasties-parboil']!['start'] = tasks['nut-chop']!['start'];
  return plan;
}

/// Opens the saved plan from planning's *See the plan*, which shows its
/// steps first, then its *Timeline*.
Future<void> openFeastTimeline(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('feast-see-plan')));
  await pumpUntilFound(tester, find.byKey(const ValueKey('feast-steps')));
  await settleBriefly(tester);
  await tester.tap(find.byKey(const ValueKey('feast-view-timeline')));
  await pumpUntilFound(tester, find.byKey(const ValueKey('feast-timeline')));
  await settleBriefly(tester);
}

/// Leaves the timeline: the header's back on a phone, *‹ Week* on a wide
/// window, where the page is full screen and the rail is gone.
Future<void> leaveFeastTimeline(WidgetTester tester) async {
  if (isWide(tester)) {
    await tester.tap(find.byKey(const ValueKey('feast-timeline-back')));
    await settleBriefly(tester);
  } else {
    await tapBack(tester);
  }
  await pumpUntilGone(tester, find.byKey(const ValueKey('feast-timeline')));
}

/// How many widgets on screen carry a string key starting [prefix].
int keyedCount(String prefix) => find
    .byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith(prefix),
        _ => false,
      },
    )
    .evaluate()
    .length;

/// Whether the window is wide enough for the rail and the two-pane Week.
bool isWide(WidgetTester tester) =>
    tester.view.physicalSize.width / tester.view.devicePixelRatio >= 1024;

/// A settle that gives up after [limit] instead of failing: a screen with a
/// spinner or a clock counting up never settles.
Future<void> settleBriefly(
  WidgetTester tester, {
  Duration limit = const Duration(seconds: 3),
}) async {
  try {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      limit,
    );
    // A settle that times out throws a FlutterError, an Error: the one this
    // helper exists to swallow.
    // ignore: avoid_catching_errors
  } on FlutterError {
    // Still animating: an ambient spinner, and positions are stable.
  }
}

/// Opens Account: the Library header's door on a phone, the rail's on a wide
/// window.
Future<void> openAccount(WidgetTester tester) async {
  if (!isWide(tester)) await tapTab(tester, FLucideIcons.library);
  await settleBriefly(tester);
  await tester.tap(find.byIcon(FLucideIcons.users).first);
  await pumpUntilFound(tester, find.text('Account'));
}

/// Brings [day] to hand on the Week: its card scrolled to on a phone, its
/// page opened from the agenda on a wide window.
Future<void> openDay(WidgetTester tester, String day) async {
  // The phone's cards are a lazy list: a late day is not built until it is
  // scrolled to, so the wait is on the screen itself.
  await pumpUntilFound(tester, find.byType(WeekView));
  if (isWide(tester)) {
    // The agenda comes first in the tree; the pane's heading is the day too
    // once it is open.
    await tester.tap(find.text(day).first);
    await settleBriefly(tester);
  } else {
    await scrollTo(tester, find.text(day));
  }
}

/// [day]'s *new feast* door: on its card on a phone, the day pane's one
/// add line on a wide window.
Finder newFeastDoor(WidgetTester tester, String day) {
  final door = find.byKey(const ValueKey('week-new-feast'));
  return isWide(tester)
      ? door
      : find.descendant(of: dayCard(day), matching: door);
}

/// Brings the Week's [finder] into view, in [day]'s card or the day pane,
/// and settles.
Future<void> showOnWeek(WidgetTester tester, String day, Finder finder) async {
  // Back from a pushed page, the Week is still sliding in for a moment.
  await pumpUntilFound(tester, find.byType(WeekView));
  await settleBriefly(tester);
  if (!isWide(tester)) {
    await scrollTo(tester, find.text(day));
  } else if (finder.evaluate().isEmpty) {
    // Back from another tab, the pane shows today again.
    await tester.tap(find.text(day).first);
    await settleBriefly(tester);
  }
  await pumpUntilFound(tester, finder);
  await tester.ensureVisible(finder.first);
  await settleBriefly(tester);
}
