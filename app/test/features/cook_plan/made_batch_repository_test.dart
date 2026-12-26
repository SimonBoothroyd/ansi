/// A batch made ahead, end to end on the real local tables: written, read
/// back, cooked and bought in its week, and used by a later one.
library;

import 'dart:io';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/cook_plan/data/cook_plan_repository_impl.dart';
import 'package:ansi/features/cook_plan/data/made_batch_repository_impl.dart';
import 'package:ansi/features/cook_plan/domain/made_batch.dart';
import 'package:ansi/features/planning/data/planning_repository_impl.dart';
import 'package:ansi/features/planning/domain/plan_change.dart';
import 'package:ansi/features/shopping/data/shopping_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../helpers/test_db.dart';

const _at = '2026-09-01T09:00:00Z';

/// Monday 31 Aug 2026, and the week after.
final _week = DateTime.utc(2026, 8, 31);
final _next = DateTime.utc(2026, 9, 7);

Future<void> _seed(PowerSyncDatabase db) async {
  for (final (id, name) in [('cumin', 'Cumin'), ('chicken', 'Chicken')]) {
    await db.execute(
      'INSERT INTO ingredient (id, household_id, canonical_name, category, '
      'default_unit, status, source, match_text) '
      "VALUES (?, 'h', ?, 'pantry', 'g', 'complete', 'seed', ?)",
      [id, name, name],
    );
  }
  Future<void> recipe(
    String id,
    String title, {
    required List<(String?, String?, double, Unit)> lines,
    double? servings,
    int? keeps,
    double? makes,
  }) async {
    await db.execute(
      'INSERT INTO recipe (id, household_id, title, servings_base, '
      'keeps_for_days, freezable, yield_qty, yield_unit, created_at, '
      "updated_at) VALUES (?, 'h', ?, ?, ?, 0, ?, ?, ?, ?)",
      [
        id,
        title,
        servings,
        keeps,
        makes,
        if (makes == null) null else 'g',
        _at,
        _at,
      ],
    );
    await db.execute(
      'INSERT INTO ingredient_group (id, household_id, recipe_id, sort_order, '
      "created_at, updated_at) VALUES (?, 'h', ?, 0, ?, ?)",
      ['$id-g', id, _at, _at],
    );
    for (final (i, (food, sub, qty, unit)) in lines.indexed) {
      await db.execute(
        'INSERT INTO recipe_line_item (id, household_id, group_id, '
        'ingredient_id, sub_recipe_id, quantity, unit, sort_order, '
        "created_at, updated_at) VALUES (?, 'h', ?, ?, ?, ?, ?, ?, ?, ?)",
        ['$id-$i', '$id-g', food, sub, qty, unit.id, i, _at, _at],
      );
    }
  }

  await recipe(
    'spice',
    'Garam Masala',
    keeps: 180,
    makes: 80,
    lines: [('cumin', null, 40, g)],
  );
  await recipe(
    'curry',
    'Chicken Curry',
    servings: 2,
    keeps: 3,
    lines: [('chicken', null, 500, g), (null, 'spice', 8, g)],
  );
}

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late SqliteMadeBatchRepository repo;
  late SqliteCookPlanRepository cook;
  late SqliteShoppingRepository shop;
  late SqlitePlanningRepository planning;

  setUp(() async {
    (db, dir) = await openTestDb();
    repo = SqliteMadeBatchRepository(db, householdId: 'h');
    cook = SqliteCookPlanRepository(db);
    shop = SqliteShoppingRepository(db, householdId: 'h');
    planning = SqlitePlanningRepository(db, householdId: 'h');
    await _seed(db);
  });

  tearDown(() => closeTestDb(db, dir));

  Future<Map<String, double>> list(DateTime week) async => {
    for (final group in (await shop.watchShoppingList(week).first).groups)
      for (final item in group.items) item.name: item.totals.single.amount,
  };

  Future<void> planCurry(DateTime week) => planning.addEntry(
    weekStart: week,
    dayOfWeek: 1,
    mealSlot: 'Dinner',
    recipeId: 'curry',
    eaterIds: const [],
    portions: 2,
  );

  test('a batch reads back whole, with its date and its title', () async {
    final id = await repo.makeBatch(
      recipeId: 'spice',
      batches: 1.5,
      madeOn: DateTime.utc(2026, 9, 6),
    );
    expect(await repo.watchMadeBatches().first, [
      MadeBatch(
        id: id,
        recipeId: 'spice',
        title: 'Garam Masala',
        batches: 1.5,
        madeOn: DateTime(2026, 9, 6),
        keepsForDays: 180,
      ),
    ]);
    final row = await db.get('SELECT * FROM made_batch');
    expect((row['household_id'], row['made_on']), ('h', '2026-09-06'));
  });

  test('its size changes; it comes off its day and back; it goes and comes '
      'back', () async {
    final id = await repo.makeBatch(
      recipeId: 'spice',
      batches: 1,
      madeOn: _week,
    );
    Future<MadeBatch?> now() async =>
        (await repo.watchMadeBatches().first).firstOrNull;
    await repo.setBatchSize(id, 2);
    expect((await now())!.batches, 2);
    await repo.removeBatch(id);
    expect(await now(), isNull);
    await repo.restoreBatch(id);
    await repo.finishBatch(id);
    expect((await now())!.goneOn, isNotNull);
    await repo.unfinishBatch(id);
    expect((await now())!.goneOn, isNull);
    expect(() => repo.setBatchSize(id, 0), throwsArgumentError);
  });

  test('its week cooks and buys it with no meal planned', () async {
    await repo.makeBatch(
      recipeId: 'spice',
      batches: 2,
      madeOn: DateTime(2026, 9, 6),
    );
    final plan = await cook.watchCookPlan(_week).first;
    expect(plan.recipes.single.madeAheadSessions.single.cookDay, 6);
    expect(await list(_week), {'Cumin': 80});
  });

  test('the next week’s curry uses it: nothing of it to buy', () async {
    await planCurry(_next);
    expect(await list(_next), {'Chicken': 500, 'Cumin': 4});
    final id = await repo.makeBatch(
      recipeId: 'spice',
      batches: 1,
      madeOn: DateTime(2026, 9, 6),
    );
    expect(await list(_next), {'Chicken': 500});
    final plan = await cook.watchCookPlan(_next).first;
    expect(plan.recipes.map((r) => r.recipeId), ['curry']);
    expect(
      plan.recipes.single.sessions.single.fromJars.single.title,
      'Garam Masala',
    );
    // Taken off its day, it was never made.
    await repo.removeBatch(id);
    expect(await list(_next), {'Chicken': 500, 'Cumin': 4});
  });

  test('Cook hears of one, in a week with nothing else', () async {
    final [before, after] = await twoEmissions(
      cook.watchCookPlan(_week),
      () => repo.makeBatch(recipeId: 'spice', batches: 1, madeOn: _week),
    );
    expect(before.recipes, isEmpty);
    expect(after.recipes, hasLength(1));
  });

  test('and so does Shop', () async {
    final [before, after] = await twoEmissions(
      shop.watchShoppingList(_week),
      () => repo.makeBatch(recipeId: 'spice', batches: 1, madeOn: _week),
    );
    expect(before.groups, isEmpty);
    expect(after.groups, hasLength(1));
  });

  group('Ansi’s changes', () {
    test('make a batch and finish one, with the rest of the card', () async {
      await planning.applyPlanChanges([
        PlanMakeBatch(recipeId: 'spice', madeOn: _week, batches: 2),
      ]);
      final batch = (await repo.watchMadeBatches().first).single;
      expect((batch.batches, batch.madeOn), (2, DateTime(2026, 8, 31)));
      await planning.applyPlanChanges([PlanFinishBatch(batch)]);
      expect((await repo.watchMadeBatches().first).single.goneOn, isNotNull);
    });

    test('one already gone refuses the whole card', () async {
      final id = await repo.makeBatch(
        recipeId: 'spice',
        batches: 1,
        madeOn: _week,
      );
      final batch = (await repo.watchMadeBatches().first).single;
      await repo.finishBatch(id);
      await expectLater(
        planning.applyPlanChanges([
          PlanMakeBatch(recipeId: 'spice', madeOn: _next, batches: 1),
          PlanFinishBatch(batch),
        ]),
        throwsA(isA<PlanChangedError>()),
      );
      expect(await repo.watchMadeBatches().first, hasLength(1));
    });
  });
}
