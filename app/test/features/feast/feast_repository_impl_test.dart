/// Feasts as they come down from the server, their plans as the server
/// writes them, and the home's kitchen, on the real PowerSync schema.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/data/feast_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/planning/data/planning_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../helpers/feast_rows.dart';
import '../../helpers/test_db.dart';

const _home = 'home-1';
final _week = DateTime(2026, 12, 21);

FeastDraft _draft({
  String name = 'Christmas dinner',
  String slot = 'Dinner',
  List<String> dishes = const ['r-roast', 'r-gravy'],
  List<String> eaters = const ['m-ada', 'm-jun'],
  int guests = 2,
  String? scaleTo,
}) => FeastDraft(
  name: name,
  mealSlot: slot,
  eatAt: 14 * 60,
  eaterIds: eaters,
  guests: guests,
  cooks: 2,
  dishes: [
    for (final id in dishes)
      FeastDishPick(
        recipeId: id,
        title: id,
        servingsBase: id == 'r-roast' ? 6 : 4,
      ),
  ],
  scaleToRecipeId: scaleTo,
);

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late SqliteFeastRepository repo;
  var tick = 0;

  // Each write a moment after the last, as on a phone.
  DateTime clock() =>
      DateTime.utc(2026, 12, 20, 9).add(Duration(milliseconds: tick++));

  setUp(() async {
    (db, dir) = await openTestDb();
    repo = SqliteFeastRepository(db, householdId: _home, clock: clock);
    for (final (id, title, serves) in [
      ('r-roast', 'Nut Roast', 6),
      ('r-gravy', 'Gravy', 4),
      ('r-roasties', 'Roasties', 4),
    ]) {
      await db.execute(
        'INSERT INTO recipe (id, household_id, title, servings_base) '
        'VALUES (?, ?, ?, ?)',
        [id, _home, title, serves],
      );
    }
    await db.execute(
      'INSERT INTO household (id, name, created_at, updated_at) '
      'VALUES (?, ?, ?, ?)',
      [_home, 'Oak Road', '2026-01-01', '2026-01-01'],
    );
  });
  tearDown(() => closeTestDb(db, dir));

  Future<List<Map<String, Object?>>> dishRows(String feastId) => db.getAll(
    'SELECT recipe_id, meal_slot, eaters, portions, deleted_at '
    'FROM plan_entry WHERE feast_id = ? ORDER BY sort_order',
    [feastId],
  );

  test('a feast reads as its row and a meal for each dish, in order', () async {
    final id = await insertFeastRows(
      db,
      householdId: _home,
      weekStart: _week,
      dayOfWeek: 4,
      draft: _draft(),
    );
    final feast = (await repo.loadFeast(id))!;
    expect(feast.name, 'Christmas dinner');
    expect(feast.dayOfWeek, 4);
    expect(feast.eatAt, 14 * 60);
    expect(feast.cooks, 2);
    expect(feast.dishes.map((d) => d.title), ['Nut Roast', 'Gravy']);
    final rows = await dishRows(id);
    expect(rows.map((r) => r['recipe_id']), ['r-roast', 'r-gravy']);
    // Everyone eating: two members and two guests.
    expect(rows.map((r) => r['portions']), [4, 4]);
    expect(jsonDecode(rows.first['eaters']! as String), ['m-ada', 'm-jun']);

    // The Week reads the dishes as meals of the feast.
    final week = await SqlitePlanningRepository(
      db,
      householdId: _home,
    ).watchWeek(_week).first;
    expect(week!.entries.where((e) => e.feastId == id).map((e) => e.recipeId), [
      'r-roast',
      'r-gravy',
    ]);
    expect(await repo.watchWeekFeasts(_week).first, hasLength(1));
  });

  test('removing takes the dishes too; undo puts back only those', () async {
    final id = await insertFeastRows(
      db,
      householdId: _home,
      weekStart: _week,
      dayOfWeek: 4,
      draft: _draft(dishes: ['r-roast', 'r-gravy', 'r-roasties']),
    );
    // A dish taken off before, as an edit saved on the server comes down.
    await db.execute(
      "UPDATE plan_entry SET deleted_at = '2026-12-01T00:00:00Z' "
      "WHERE feast_id = ? AND recipe_id = 'r-roasties'",
      [id],
    );
    final removed = await repo.removeFeast(id);
    expect(await repo.loadFeast(id), isNull);
    expect((await dishRows(id)).where((r) => r['deleted_at'] == null), isEmpty);
    await repo.restoreFeast(removed);
    expect((await repo.loadFeast(id))!.dishes.map((d) => d.recipeId), [
      'r-roast',
      'r-gravy',
    ]);
  });

  test('the plan row is named by the feast, so two phones write one row', () {
    expect(feastPlanRowId('f-1'), feastPlanRowId('f-1'));
    expect(feastPlanRowId('f-1'), isNot(feastPlanRowId('f-2')));
  });

  test('a plan the server wrote reads back', () async {
    final id = await insertFeastRows(
      db,
      householdId: _home,
      weekStart: _week,
      dayOfWeek: 4,
      draft: _draft(),
    );
    expect(await repo.loadPlan(id), isNull);
    await _savePlan(
      db,
      id,
      fingerprint: 'f' * 64,
      spentUsd: 0.94,
      clashes: const [
        {'rule': 'ovenClash', 'message': 'Two temperatures.'},
      ],
    );
    final rows = await db.getAll('SELECT id FROM feast_plan');
    expect(rows.map((r) => r['id']), [feastPlanRowId(id)]);
    final saved = (await repo.loadPlan(id))!;
    expect(saved.hasPlan, isTrue);
    expect(saved.fingerprint, 'f' * 64);
    expect(saved.spentUsd, closeTo(0.94, 1e-9));
    expect(saved.clashes?.single['rule'], 'ovenClash');
  });

  group('what the kitchen does', () {
    Future<String> planned() async {
      final id = await insertFeastRows(
        db,
        householdId: _home,
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(),
      );
      await _savePlan(db, id, fingerprint: 'f' * 64, spentUsd: 0.5);
      return id;
    }

    final at = DateTime.utc(2026, 12, 25, 11, 29);

    const peeled = FeastTap(cause: 'peel', finishes: {'peel'});

    test('a tick, a second phone’s tick of it, and its undo', () async {
      final id = await planned();
      expect(await repo.watchLive(id).first, isA<FeastLive>());
      await repo.tap(id, peeled, at: at);
      // Another phone ticks the same job: the same row.
      await repo.tap(id, peeled, at: at);
      final rows = await db.getAll('SELECT id FROM feast_tick');
      expect(rows.map((r) => r['id']), [feastTickRowId(id, 'peel')]);
      final live = await repo.watchLive(id).first;
      expect(live.ticks.keys, ['peel']);
      expect(live.ticks['peel']!.isAtSameMomentAs(at), isTrue);

      await repo.untap(id, peeled);
      expect((await repo.watchLive(id).first).ticks, isEmpty);
      await repo.tap(id, peeled, at: at);
      expect((await repo.watchLive(id).first).ticks.keys, ['peel']);
    });

    test('one tap: what it ends, what it starts and what it costs, and all '
        'of it back', () async {
      final id = await planned();
      const out = FeastTap(
        cause: 'roast',
        finishes: {'roast'},
        starts: {'rest'},
        slip: 6,
        kept: {'roast', 'rest', 'yorks'},
      );
      await repo.tap(id, out, at: at);
      await repo.tap(id, out, at: at);
      final live = await repo.watchLive(id).first;
      expect(live.ticks.keys, ['roast']);
      expect(live.starts.keys, ['rest']);
      expect(live.starts['rest']!.isAtSameMomentAs(at), isTrue);
      expect(live.nudgedBy, 6, reason: 'two phones, one tap, one slip');
      expect(live.nudgedFor('rest'), 0);
      expect(live.nudgedFor('gravy'), 6);

      await repo.untap(id, out);
      final back = await repo.watchLive(id).first;
      expect(back.ticks, isEmpty);
      expect(back.starts, isEmpty);
      expect(back.nudgedBy, 0);
    });

    test('nudges come back in the order they were made', () async {
      final id = await planned();
      await repo.tap(
        id,
        const FeastTap(cause: 'b', starts: {'b'}, slip: 5, kept: {'b', 'a'}),
        at: at.add(const Duration(minutes: 1)),
      );
      await repo.tap(
        id,
        const FeastTap(cause: 'a', starts: {'a'}, slip: 10, kept: {'a'}),
        at: at,
      );
      final live = await repo.watchLive(id).first;
      expect([for (final n in live.nudges) n.minutes], [10, 5]);
      expect(live.nudges.last.kept, {'a', 'b'});
      expect(live.nudgedBy, 15);
      final kept = await db.get(
        'SELECT kept FROM feast_nudge WHERE minutes = 5',
      );
      expect(jsonDecode(kept['kept'] as String), ['a', 'b']);
    });

    test('longer costs dinner too, and Undo takes both back', () async {
      final id = await planned();
      final press = await repo.extend(
        id,
        'roast',
        minutes: 5,
        at: at,
        move: const FeastTap(cause: 'roast', slip: 5, kept: {'roast'}),
      );
      var live = await repo.watchLive(id).first;
      expect(live.extended, {'roast': 5});
      expect(live.nudgedBy, 5);
      await repo.undoExtend(press);
      live = await repo.watchLive(id).first;
      expect(live.extended, isEmpty);
      expect(live.nudgedBy, 0);
    });

    test('an edit: changed, added, taken out and dinner, in order; and '
        'taken back', () async {
      final id = await planned();
      const mine = FeastTask(
        id: 'own-1',
        dish: 'roast',
        label: 'Baste it',
        kind: FeastTaskKind.hands,
        start: 780,
        minutes: 5,
        after: ['roast'],
      );
      await repo.edit(id, changes: const {'own-1': mine, 'peel': null}, at: at);
      final second = await repo.edit(
        id,
        changes: {'own-1': mine.movedTo(790)},
        serveAt: 850,
        at: at.add(const Duration(minutes: 1)),
      );
      var live = await repo.watchLive(id).first;
      expect(live.edits, hasLength(2));
      expect(live.edits.first.changes['own-1']!.toJson(), mine.toJson());
      expect(live.edits.first.changes, containsPair('peel', null));
      expect(live.edits.first.serveAt, isNull);
      expect(live.edits.last.changes['own-1']!.start, 790);
      expect(live.serveAt(840), 850);
      await repo.undoEdit(second);
      live = await repo.watchLive(id).first;
      expect(live.edits.single.changes['own-1']!.start, 780);
    });

    test('each +1 min adds to its timer, two phones at once both', () async {
      final id = await planned();
      await repo.extend(id, 'roast', minutes: 1, at: at);
      await repo.extend(id, 'roast', minutes: 1, at: at);
      await repo.extend(id, 'yorks', minutes: -1, at: at);
      final live = await repo.watchLive(id).first;
      expect(live.extended, {'roast': 2, 'yorks': -1});
    });

    test('a plan made again starts with nothing done to it', () async {
      final id = await planned();
      await repo.tap(
        id,
        const FeastTap(
          cause: 'peel',
          finishes: {'peel'},
          starts: {'roast'},
          slip: 5,
        ),
        at: at,
      );
      await repo.extend(id, 'peel', minutes: 1, at: at);
      await repo.edit(id, changes: const {'peel': null}, at: at);
      expect((await repo.watchLive(id).first).ticks, isNotEmpty);
      await _savePlan(db, id, fingerprint: 'e' * 64, spentUsd: 0.6);
      final live = await repo.watchLive(id).first;
      expect(live.ticks, isEmpty);
      expect(live.nudges, isEmpty);
      expect(live.extended, isEmpty);
      expect(live.starts, isEmpty);
      expect(live.edits, isEmpty);
    });

    test('a tick or a nudge the server sent back still reads', () async {
      final id = await planned();
      final row = await db.get(
        'SELECT planned_at FROM feast_plan WHERE id = ?',
        [feastPlanRowId(id)],
      );
      // The server writes the same instant its own way.
      final server = DateTime.parse(
        row['planned_at'] as String,
      ).toUtc().toIso8601String().replaceFirst('T', ' ');
      await db.execute(
        'INSERT INTO feast_tick (id, household_id, feast_id, task_id, '
        'plan_planned_at, ticked_at) VALUES (?, ?, ?, ?, ?, ?)',
        ['t-1', _home, id, 'peel', server, '2026-12-25 11:29:00Z'],
      );
      expect((await repo.watchLive(id).first).ticks.keys, ['peel']);
    });

    test('a tick wants a plan to tick', () async {
      final id = await insertFeastRows(
        db,
        householdId: _home,
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(),
      );
      await expectLater(repo.tap(id, peeled, at: at), throwsStateError);
      expect(await repo.watchLive(id).first, same(FeastLive.none));
    });
  });

  test('the kitchen is the home’s, null until set', () async {
    final kitchens = SqliteHomeKitchenRepository(db, householdId: _home);
    expect(await kitchens.loadKitchen(), isNull);
    expect(await kitchens.watchHomeName().first, 'Oak Road');
    const set = HomeKitchen(
      ovens: [HomeOven(shelves: 3, sheets: 2)],
      small: 1,
      medium: 2,
      large: 2,
    );
    await kitchens.setKitchen(set);
    expect(await kitchens.loadKitchen(), set);
    expect(await kitchens.watchKitchen().first, set);
    final other = SqliteHomeKitchenRepository(db, householdId: 'home-2');
    expect(await other.loadKitchen(), isNull);
  });

  group('copying last week', () {
    final next = _week.add(const Duration(days: 7));
    late SqlitePlanningRepository planning;

    setUp(() => planning = SqlitePlanningRepository(db, householdId: _home));

    Future<String> plannedFeast() async {
      final id = await insertFeastRows(
        db,
        householdId: _home,
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(scaleTo: 'r-roast'),
      );
      await _savePlan(db, id, fingerprint: 'f' * 64, spentUsd: 0.94);
      return id;
    }

    test('copies a feast as a feast, unplanned, and counts it once', () async {
      final source = await plannedFeast();
      await planning.addEntry(
        weekStart: _week,
        dayOfWeek: 1,
        mealSlot: 'Lunch',
        recipeId: 'r-roasties',
        eaterIds: const ['m-ada'],
      );

      final result = await planning.copyLastWeek(next);
      expect(result.meals, 2, reason: 'the lunch and the feast, once');

      final copies = await repo.watchWeekFeasts(next).first;
      expect(copies, hasLength(1));
      final copy = copies.single;
      final was = (await repo.loadFeast(source))!;
      expect(copy.id, isNot(source));
      expect(copy.id, copiedFeastRowId(source, '2026-12-28'));
      expect(copy.name, was.name);
      expect(copy.mealSlot, was.mealSlot);
      expect(copy.dayOfWeek, was.dayOfWeek);
      expect(copy.eatAt, was.eatAt);
      expect(copy.eaterIds, was.eaterIds);
      expect(copy.guests, was.guests);
      expect(copy.cooks, was.cooks);
      expect(copy.scaleToRecipeId, 'r-roast');
      expect(copy.dishes.map((d) => d.recipeId), ['r-roast', 'r-gravy']);
      expect(
        await repo.loadPlan(copy.id),
        isNull,
        reason: 'the plan stays behind: the copy is planned again',
      );

      final week = await planning.watchWeek(next).first;
      expect(week!.entries, hasLength(3));
      expect(
        week.entries.where((e) => e.feastId == copy.id).map((e) => e.portions),
        [6, 6],
      );
      expect(
        week.entries.where((e) => e.feastId == null).map((e) => e.recipeId),
        ['r-roasties'],
      );
      // Last week's feast is untouched.
      expect((await repo.loadPlan(source))!.hasPlan, isTrue);
      expect((await repo.loadFeast(source))!.dishes, hasLength(2));
    });

    test('two phones copying at once write the same rows', () async {
      final source = await plannedFeast();
      final (other, otherDir) = await openTestDb();
      addTearDown(() => closeTestDb(other, otherDir));
      // The other phone has the same week, synced down.
      for (final table in ['week_plan', 'feast', 'plan_entry', 'recipe']) {
        for (final row in await db.getAll('SELECT * FROM $table')) {
          final cols = row.keys.toList();
          await other.execute(
            'INSERT INTO $table (${cols.join(', ')}) '
            'VALUES (${List.filled(cols.length, '?').join(', ')})',
            [for (final c in cols) row[c]],
          );
        }
      }
      await planning.copyLastWeek(next);
      await SqlitePlanningRepository(
        other,
        householdId: _home,
      ).copyLastWeek(next);

      Future<Set<String>> feastRows(PowerSyncDatabase d) async => {
        for (final r in await d.getAll(
          'SELECT id FROM feast WHERE id <> ? AND deleted_at IS NULL',
          [source],
        ))
          r['id']! as String,
      };
      Future<Set<String>> dishIds(PowerSyncDatabase d, String feast) async => {
        for (final r in await d.getAll(
          'SELECT id FROM plan_entry WHERE feast_id = ?',
          [feast],
        ))
          r['id']! as String,
      };
      final mine = await feastRows(db);
      expect(mine, hasLength(1));
      expect(await feastRows(other), mine);
      expect(await dishIds(other, mine.single), await dishIds(db, mine.single));
    });

    test('a copy that stands is left alone; one deleted comes back, '
        'unplanned', () async {
      await plannedFeast();
      await planning.copyLastWeek(next);
      final copy = (await repo.watchWeekFeasts(next).first).single;
      // Renamed on the server, come down.
      await db.execute("UPDATE feast SET name = 'Boxing Day' WHERE id = ?", [
        copy.id,
      ]);

      await planning.copyLastWeek(next);
      final after = await repo.watchWeekFeasts(next).first;
      expect(after.map((f) => f.name), ['Boxing Day']);
      expect(after.single.dishes, hasLength(2));

      await _savePlan(db, copy.id, fingerprint: 'f' * 64, spentUsd: 0.5);
      await repo.removeFeast(copy.id);
      await planning.copyLastWeek(next);
      final back = (await repo.watchWeekFeasts(next).first).single;
      expect(back.id, copy.id);
      expect(back.name, 'Christmas dinner');
      expect(back.dishes, hasLength(2));
      expect(await repo.loadPlan(copy.id), isNull);
    });
  });
}

var _planned = 0;

/// A plan as the server writes it and sync brings it down: the row the
/// feast names, each a moment after the last.
Future<void> _savePlan(
  PowerSyncDatabase db,
  String feastId, {
  required String fingerprint,
  required double spentUsd,
  Map<String, Object?> plan = const {'tasks': <Object?>[]},
  Map<String, Object?> setup = const {'serve_at': '14:00'},
  List<Map<String, Object?>>? clashes,
}) async {
  final id = feastPlanRowId(feastId);
  final at = DateTime.utc(
    2026,
    12,
    20,
    10,
  ).add(Duration(seconds: _planned++)).toIso8601String();
  await db.execute('DELETE FROM feast_plan WHERE id = ?', [id]);
  await db.execute(
    'INSERT INTO feast_plan (id, household_id, feast_id, plan, setup, '
    'fingerprint, clashes, spent_usd, planned_at, created_at, updated_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      id,
      _home,
      feastId,
      jsonEncode(plan),
      jsonEncode(setup),
      fingerprint,
      if (clashes == null) null else jsonEncode(clashes),
      spentUsd,
      at,
      at,
      at,
    ],
  );
}
