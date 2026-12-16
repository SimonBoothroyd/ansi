/// Feasts, their plans, the home's kitchen and the conversation kept on the
/// phone, on the real PowerSync schema.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/data/feast_conversation_store_impl.dart';
import 'package:ansi/features/feast/data/feast_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_collation.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/planning/data/planning_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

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

  test('a feast is its row and a meal for each dish, in order', () async {
    final id = await repo.createFeast(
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

  test('Scale to makes every dish for that dish’s servings', () async {
    final id = await repo.createFeast(
      weekStart: _week,
      dayOfWeek: 4,
      draft: _draft(scaleTo: 'r-roast'),
    );
    expect((await dishRows(id)).map((r) => r['portions']), [6, 6]);
    expect((await repo.loadFeast(id))!.scaleToRecipeId, 'r-roast');
  });

  test('an edit brings the dishes in line', () async {
    final id = await repo.createFeast(
      weekStart: _week,
      dayOfWeek: 4,
      draft: _draft(),
    );
    await repo.updateFeast(
      id,
      _draft(
        name: 'Christmas lunch',
        slot: 'Lunch',
        dishes: ['r-roast', 'r-roasties'],
        guests: 0,
      ),
    );
    final rows = await dishRows(id);
    final live = [
      for (final r in rows)
        if (r['deleted_at'] == null) r,
    ];
    expect(live.map((r) => r['recipe_id']), ['r-roast', 'r-roasties']);
    expect(live.map((r) => r['meal_slot']), ['Lunch', 'Lunch']);
    expect(live.map((r) => r['portions']), [2, 2]);
    expect(
      rows.singleWhere((r) => r['recipe_id'] == 'r-gravy')['deleted_at'],
      isNotNull,
    );
    expect((await repo.loadFeast(id))!.name, 'Christmas lunch');
  });

  test('removing takes the dishes too; undo puts back only those', () async {
    final id = await repo.createFeast(
      weekStart: _week,
      dayOfWeek: 4,
      draft: _draft(dishes: ['r-roast', 'r-gravy', 'r-roasties']),
    );
    await repo.updateFeast(id, _draft());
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

  test(
    'under way, then saved: the marker clears and the plan reads back',
    () async {
      final id = await repo.createFeast(
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(),
      );
      expect(await repo.loadPlan(id), isNull);
      await repo.markUnderWay(id, memberId: 'm-ada', device: 'phone-a');
      // A second phone says the same on the same row.
      await repo.markUnderWay(id, memberId: 'm-jun', device: 'phone-b');
      final rows = await db.getAll('SELECT id FROM feast_plan');
      expect(rows.map((r) => r['id']), [feastPlanRowId(id)]);
      final marked = (await repo.loadPlan(id))!;
      expect(marked.hasPlan, isFalse);
      expect(marked.underWay?.device, 'phone-b');
      expect(marked.underWay?.memberId, 'm-jun');

      await repo.savePlan(
        id,
        plan: const {'tasks': <Object?>[]},
        setup: const {'serve_at': '14:00'},
        fingerprint: 'f' * 64,
        spentUsd: 0.94,
        plannedBy: 'm-jun',
      );
      final saved = (await repo.loadPlan(id))!;
      expect(saved.hasPlan, isTrue);
      expect(saved.underWay, isNull);
      expect(saved.fingerprint, 'f' * 64);
      expect(saved.spentUsd, closeTo(0.94, 1e-9));
      expect(saved.clashes, isNull);

      await repo.markUnderWay(id, memberId: 'm-ada', device: 'phone-a');
      await repo.clearUnderWay(id);
      final cleared = (await repo.loadPlan(id))!;
      expect(cleared.underWay, isNull);
      expect(cleared.hasPlan, isTrue, reason: 'the plan outlives the marker');
    },
  );

  group('ticks and nudges', () {
    Future<String> planned() async {
      final id = await repo.createFeast(
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(),
      );
      await repo.savePlan(
        id,
        plan: const {'tasks': <Object?>[]},
        setup: const {'serve_at': '14:00'},
        fingerprint: 'f' * 64,
        spentUsd: 0.5,
      );
      return id;
    }

    final at = DateTime.utc(2026, 12, 25, 11, 29);

    test('a tick, a second phone’s tick of it, and its undo', () async {
      final id = await planned();
      expect(await repo.watchLive(id).first, isA<FeastLive>());
      await repo.setTick(id, 'peel', done: true, at: at);
      // Another phone ticks the same job: the same row.
      await repo.setTick(id, 'peel', done: true, at: at);
      final rows = await db.getAll('SELECT id FROM feast_tick');
      expect(rows.map((r) => r['id']), [feastTickRowId(id, 'peel')]);
      final live = await repo.watchLive(id).first;
      expect(live.ticks.keys, ['peel']);
      expect(live.ticks['peel']!.isAtSameMomentAs(at), isTrue);

      await repo.setTick(id, 'peel', done: false, at: at);
      expect((await repo.watchLive(id).first).ticks, isEmpty);
      await repo.setTick(id, 'peel', done: true, at: at);
      expect((await repo.watchLive(id).first).ticks.keys, ['peel']);
    });

    test('nudges come back in the order they were made', () async {
      final id = await planned();
      await repo.nudge(
        id,
        minutes: -5,
        kept: const {'b', 'a'},
        at: at.add(const Duration(minutes: 1)),
      );
      await repo.nudge(id, minutes: 10, kept: const {'a'}, at: at);
      final live = await repo.watchLive(id).first;
      expect([for (final n in live.nudges) n.minutes], [10, -5]);
      expect(live.nudges.last.kept, {'a', 'b'});
      expect(live.nudgedBy, 5);
      final kept = await db.get(
        'SELECT kept FROM feast_nudge WHERE minutes = -5',
      );
      expect(jsonDecode(kept['kept'] as String), ['a', 'b']);
    });

    test('each +1 min adds to its timer, two phones at once both', () async {
      final id = await planned();
      await repo.extend(id, 'roast', minutes: 1, at: at);
      await repo.extend(id, 'roast', minutes: 1, at: at);
      await repo.extend(id, 'yorks', minutes: -1, at: at);
      final live = await repo.watchLive(id).first;
      expect(live.extended, {'roast': 2, 'yorks': -1});
    });

    test('a plan made again starts with no ticks and no nudges', () async {
      final id = await planned();
      await repo.setTick(id, 'peel', done: true, at: at);
      await repo.nudge(id, minutes: 5, kept: const {}, at: at);
      await repo.extend(id, 'peel', minutes: 1, at: at);
      expect((await repo.watchLive(id).first).ticks, isNotEmpty);
      await repo.savePlan(
        id,
        plan: const {'tasks': <Object?>[]},
        setup: const {'serve_at': '14:00'},
        fingerprint: 'e' * 64,
        spentUsd: 0.6,
      );
      final live = await repo.watchLive(id).first;
      expect(live.ticks, isEmpty);
      expect(live.nudges, isEmpty);
      expect(live.extended, isEmpty);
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
      final id = await repo.createFeast(
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(),
      );
      await expectLater(
        repo.setTick(id, 'peel', done: true, at: at),
        throwsStateError,
      );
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

  test('the conversation is kept on this phone across a restart', () async {
    final store = SqliteFeastConversationStore(db);
    final c = FeastConversation.start(
      fingerprint: 'a' * 64,
      setup: const {'serve_at': '14:00'},
      firstTurn: '{"title":"Christmas dinner"}',
      spentUsd: 0.12,
    ).keepPlanning();
    await store.save('f-1', c);
    final again = await SqliteFeastConversationStore(db).load('f-1');
    expect(again!.round, 2);
    expect(again.spentUsd, closeTo(0.12, 1e-9));
    expect(again.messages.single['content'], '{"title":"Christmas dinner"}');
    // Never uploaded: the seed rows are queued, the conversation is not.
    final tables = {for (final o in await queuedCrudOps(db)) o['type']};
    expect(tables, isNot(contains('feast_conversation')));
    expect(tables, containsAll(<String>{'recipe', 'household'}));
    await store.clear('f-1');
    expect(await store.load('f-1'), isNull);
  });

  group('copying last week', () {
    final next = _week.add(const Duration(days: 7));
    late SqlitePlanningRepository planning;

    setUp(() => planning = SqlitePlanningRepository(db, householdId: _home));

    Future<String> plannedFeast() async {
      final id = await repo.createFeast(
        weekStart: _week,
        dayOfWeek: 4,
        draft: _draft(scaleTo: 'r-roast'),
      );
      await repo.savePlan(
        id,
        plan: const {'tasks': <Object?>[]},
        setup: const {'serve_at': '14:00'},
        fingerprint: 'f' * 64,
        spentUsd: 0.94,
      );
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
      await repo.updateFeast(copy.id, _draft(name: 'Boxing Day'));

      await planning.copyLastWeek(next);
      final after = await repo.watchWeekFeasts(next).first;
      expect(after.map((f) => f.name), ['Boxing Day']);
      expect(after.single.dishes, hasLength(2));

      await repo.savePlan(
        copy.id,
        plan: const {'tasks': <Object?>[]},
        setup: const {'serve_at': '14:00'},
        fingerprint: 'f' * 64,
        spentUsd: 0.5,
      );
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
