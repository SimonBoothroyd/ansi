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
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/planning/presentation/week_view.dart'
    show WeekView;
import 'package:ansi/features/recipes/data/recipe_repository_impl.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:powersync/powersync.dart' hide Column;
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

/// A plan for the feast [turn] describes that passes every rule: the first
/// dish roasts in the first oven on a timer while the cooks work, the last
/// dish takes a ring, and each cook's hands-on jobs run back to back to the
/// table. Every task keeps its breakdown task's id, so the recipe's hold is
/// its own. The roast's timer is the plan's own (the seeded recipes give
/// none for the checker to hold it to), so the timeline has one to run.
Map<String, Object?> feastPassingPlan(
  Map<String, Object?> turn, {
  required int holdsMinutes,
}) {
  final setup = turn['setup']! as Map<String, Object?>;
  final serve = parseClock(setup['serve_at']! as String);
  final cooks = [
    for (final c in setup['cooks']! as List) (c as Map)['id'] as String,
  ];
  final kitchen = setup['kitchen']! as Map<String, Object?>;
  final oven = ((kitchen['ovens']! as List).first as Map)['id'] as String;
  final rings = kitchen['hob_rings']! as int;
  final breakdowns = [
    for (final b in turn['breakdowns']! as List) b as Map<String, Object?>,
  ];
  final tasks = <Map<String, Object?>>[];
  final queue = <String, List<Map<String, Object?>>>{};
  for (final (i, b) in breakdowns.indexed) {
    final first = (b['tasks']! as List).first as Map<String, Object?>;
    final task = <String, Object?>{
      'id': first['id'],
      'dish': b['dish'],
      'sources': first['sources'],
      'holds_minutes': holdsMinutes,
    };
    if (i == 0) {
      tasks.add({
        ...task,
        'label': 'In the oven',
        'kind': 'passive',
        'start': formatClock(serve - 75),
        'minutes': 60,
        'cook': cooks.first,
        'station': {'oven': oven, 'shelf': 1, 'temp_c': 190},
        'timer': {'low_seconds': 3600, 'high_seconds': 3600},
      });
      continue;
    }
    final last = i == breakdowns.length - 1;
    final cook = cooks[(i - 1) % cooks.length];
    (queue[cook] ??= []).add({
      ...task,
      'label': last ? 'On the hob' : 'Make it',
      'kind': 'hands',
      'minutes': 20,
      'cook': cook,
      if (last && rings > 0) 'station': {'hob': 1},
    });
  }
  for (final jobs in queue.values) {
    for (final (i, job) in jobs.indexed) {
      job['start'] = formatClock(serve - 20 * (jobs.length - i));
      tasks.add(job);
    }
  }
  return {'tasks': tasks};
}

/// [feastPassingPlan] broken twice over: the roast comes out an hour and a
/// quarter before anyone eats, and the first cook's two jobs start together.
Map<String, Object?> feastClashingPlan(
  Map<String, Object?> turn, {
  required int holdsMinutes,
}) {
  final plan = feastPassingPlan(turn, holdsMinutes: holdsMinutes);
  final tasks = (plan['tasks']! as List).cast<Map<String, Object?>>();
  final serve = parseClock((turn['setup']! as Map)['serve_at']! as String);
  tasks.first['start'] = formatClock(serve - 150);
  final cook = tasks[1]['cook'];
  final same = [
    for (final t in tasks.skip(1))
      if (t['cook'] == cook) t,
  ];
  if (same.length > 1) same.first['start'] = same.last['start'];
  return plan;
}

/// Opens the saved plan's timeline from planning's *See the plan*.
Future<void> openFeastTimeline(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('feast-see-plan')));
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
