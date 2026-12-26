/// A batch made ahead, end to end on the real local tables: written, read
/// back, cooked and bought in its week, and used by a later one.
library;

import 'dart:io';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/cook_plan/data/cook_plan_repository_impl.dart';
import 'package:ansi/features/cook_plan/data/made_batch_repository_impl.dart';
import 'package:ansi/features/cook_plan/domain/made_batch.dart';
import 'package:ansi/features/cook_plan/presentation/made_batch_format.dart';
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
        yields: const [(qty: 80, unit: g)],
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

  group('what is left', () {
    // Wednesday of the week after the batch.
    final today = DateTime(2026, 9, 9);
    late String id;

    setUp(() async {
      repo = SqliteMadeBatchRepository(
        db,
        householdId: 'h',
        clock: () => today,
      );
      cook = SqliteCookPlanRepository(db, clock: () => today);
      shop = SqliteShoppingRepository(db, householdId: 'h', clock: () => today);
      await db.execute(
        'INSERT INTO household_member (id, household_id, display_name, '
        'sort_order, portion_factor, created_at, updated_at) '
        "VALUES ('m1', 'h', 'Ada', 0, 1, ?, ?)",
        [_at, _at],
      );
      id = await repo.makeBatch(
        recipeId: 'spice',
        batches: 1,
        madeOn: DateTime(2026, 9, 6),
      );
    });

    /// Curry for one on [day] of [week], 4 g of the spice; ticked if [eaten].
    Future<String> curry(
      DateTime week,
      int day, {
      bool eaten = false,
      int portions = 1,
    }) async {
      await planning.addEntry(
        weekStart: week,
        dayOfWeek: day,
        mealSlot: 'Dinner',
        recipeId: 'curry',
        eaterIds: const ['m1'],
        portions: portions,
      );
      final entry = await db.get(
        'SELECT pe.id FROM plan_entry pe '
        'JOIN week_plan wp ON wp.id = pe.week_plan_id '
        'WHERE wp.week_start_date = ? AND pe.day_of_week = ?',
        [week.toIso8601String().substring(0, 10), day],
      );
      if (eaten) {
        await planning.setMealEaten(
          entry['id'] as String,
          memberId: 'm1',
          eatenAt: today.toUtc(),
        );
      }
      return entry['id'] as String;
    }

    Future<double> grams() async =>
        (await repo.watchJarCounts(today: today).first).single.left * 80;

    test('is all of it, less what the dishes ticked took, '
        'week after week', () async {
      expect(await grams(), 80);
      await curry(_next, 1, eaten: true);
      expect(await grams(), closeTo(76, 1e-9));
      // Next week's is only planned.
      await curry(DateTime.utc(2026, 9, 14), 0);
      expect(await grams(), closeTo(76, 1e-9));
      final count = (await repo.watchJarCounts(today: today).first).single;
      expect(count.coming.single.day, DateTime(2026, 9, 14));
    });

    test('moves the moment somebody ticks', () async {
      final entry = await curry(_next, 1);
      final [before, after] = await twoEmissions(
        repo.watchJarCounts(today: today),
        () => planning.setMealEaten(
          entry,
          memberId: 'm1',
          eatenAt: today.toUtc(),
        ),
      );
      expect(before.single.left * 80, 80);
      expect(after.single.left * 80, closeTo(76, 1e-9));
    });

    test('is put right by hand, and still counts down from there', () async {
      await curry(_next, 0, eaten: true);
      await repo.setLeft(id, 0.25);
      expect(await grams(), closeTo(20, 1e-9));
      final row = await db.get('SELECT * FROM made_batch_change');
      expect((row['household_id'], row['made_batch_id']), ('h', id));
      expect(row['batches'], closeTo(-0.7, 1e-9));
      await curry(_next, 1, eaten: true);
      expect(await grams(), closeTo(16, 1e-9));
      // Saying what it already says writes nothing.
      await repo.setLeft(id, 0.2);
      expect(await db.getAll('SELECT id FROM made_batch_change'), hasLength(1));
      expect(() => repo.setLeft(id, -1), throwsArgumentError);
    });

    test('too little for a dish to come: Cook and Shop both say so', () async {
      await curry(_next, 4, portions: 2);
      expect((await shop.watchShoppingList(_next).first).shortJars, isEmpty);
      // 2 g left, and Friday's wants 8.
      final [before, after] = await twoEmissions(
        shop.watchShoppingList(_next),
        () => repo.setLeft(id, 2 / 80),
      );
      expect(before.shortJars, isEmpty);
      final note = after.shortJars.single;
      expect(note.recipeTitle, 'Chicken Curry');
      expect(shortJarWords(note.use), 'about 6 g short of Garam Masala');
      final plan = await cook.watchCookPlan(_next).first;
      expect(
        fromJarLine(plan.recipes.single.sessions.single.fromJars.single),
        'Garam Masala, 8 g, from the jar you made on 6 Sep. '
        'Only about 2 g left.',
      );
      // Still from the jar: nothing of it is bought until it is all gone.
      expect(await list(_next), {'Chicken': 500});
    });

    test('a batch in a week with no meals takes from the jar too', () async {
      // The curry itself, made ahead for the freezer: 8 g of the spice.
      await repo.makeBatch(
        recipeId: 'curry',
        batches: 1,
        madeOn: DateTime(2026, 9, 8),
      );
      final counts = await repo.watchJarCounts(today: today).first;
      final spice = counts.firstWhere((c) => c.jar.id == id);
      expect(spice.left * 80, closeTo(72, 1e-9));
    });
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
