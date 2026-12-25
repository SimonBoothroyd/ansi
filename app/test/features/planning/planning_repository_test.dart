import 'dart:async';
import 'dart:io';

import 'package:ansi/core/units/macros.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/planning/data/planning_repository_impl.dart';
import 'package:ansi/features/planning/data/week_variant_repository_impl.dart';
import 'package:ansi/features/planning/domain/plan_change.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/domain/week_macros.dart';
import 'package:ansi/features/recipes/domain/line_override.dart';
import 'package:ansi/features/recipes/domain/recipe_macros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../../helpers/leftover_rows.dart';
import '../../helpers/test_db.dart';

/// Inserts a bare recipe row (the planner only reads id/title for entries).
Future<void> _insertRecipe(
  PowerSyncDatabase db,
  String id,
  String title,
) async {
  final now = DateTime.now().toUtc().toIso8601String();
  await db.execute(
    'INSERT INTO recipe (id, household_id, title, servings_base, created_at, '
    'updated_at) VALUES (?, ?, ?, ?, ?, ?)',
    [id, 'h', title, 2, now, now],
  );
}

/// A vocab row — the other half of the entry XOR (step 8.14).
Future<void> _insertIngredient(
  PowerSyncDatabase db,
  String id,
  String name, {
  String? macros,
  double? density,
  double? pieceBasisAmount,
}) async {
  final now = DateTime.now().toUtc().toIso8601String();
  await db.execute(
    'INSERT INTO ingredient (id, household_id, canonical_name, default_unit, '
    'match_text, macros, macros_basis, density_g_per_ml, piece_basis_amount, '
    'status, created_at, updated_at) '
    "VALUES (?, ?, ?, 'g', ?, ?, 'per_g', ?, ?, ?, ?, ?)",
    [
      id,
      'h',
      name,
      name.toLowerCase(),
      macros,
      density,
      pieceBasisAmount,
      if (macros == null) 'stub' else 'complete',
      now,
      now,
    ],
  );
}

Future<void> _insertMeasure(
  PowerSyncDatabase db,
  String id,
  String ingredientId,
  String label,
  double amount,
) async {
  final now = DateTime.now().toUtc().toIso8601String();
  await db.execute(
    'INSERT INTO ingredient_measure (id, household_id, ingredient_id, label, '
    'basis_amount, sort_order, created_at, updated_at) '
    'VALUES (?, ?, ?, ?, ?, 0, ?, ?)',
    [id, 'h', ingredientId, label, amount, now, now],
  );
}

Future<void> _insertMember(
  PowerSyncDatabase db,
  String id,
  String name,
  int sortOrder,
) async {
  final now = DateTime.now().toUtc().toIso8601String();
  await db.execute(
    'INSERT INTO household_member (id, household_id, display_name, sort_order, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)',
    [id, 'h', name, sortOrder, now, now],
  );
}

/// The first day of the active test week and the one before it — Mondays,
/// because a Monday-start household is what the app defaults to, and the whole
/// point of the assertions below is that its output has not moved.
final _thisWeek = DateTime.utc(2026, 8, 24);
final _lastWeek = DateTime.utc(2026, 8, 17);

/// The same week under a Sunday-start household: Sun 23 Aug – Sat 29 Aug.
final _thisWeekSunday = DateTime.utc(2026, 8, 23);

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late SqlitePlanningRepository repo;

  setUp(() async {
    (db, dir) = await openTestDb();
    repo = SqlitePlanningRepository(db, householdId: 'h');
  });

  tearDown(() => closeTestDb(db, dir));

  group('members', () {
    test('reads the synced household members in display order', () async {
      // Members are server-owned (onboarding); the app reads them. Seed the
      // synced table directly, as sync would.
      await _insertMember(db, 'm2', 'Jun', 1);
      await _insertMember(db, 'm1', 'Ada', 0);
      final members = await repo.watchMembers().first;
      expect(members.map((m) => m.displayName), ['Ada', 'Jun']);
    });

    test('a tombstoned member is not pickable', () async {
      await _insertMember(db, 'm1', 'Ada', 0);
      await _insertMember(db, 'm2', 'Gone', 1);
      await db.execute(
        "UPDATE household_member SET deleted_at = '2026-01-01T00:00:00Z' "
        "WHERE id = 'm2'",
      );
      final members = await repo.watchMembers().first;
      expect(members.map((m) => m.displayName), ['Ada']);
    });

    test(
      'a member row without a factor reads 1 — the column’s own default',
      () async {
        await _insertMember(db, 'm1', 'Ada', 0);
        expect((await repo.watchMembers().first).single.portionFactor, 1);
      },
    );

    test('setPortionFactor writes the one client-owned column and watchMembers '
        're-emits it', () async {
      await _insertMember(db, 'm1', 'Ada', 0);
      await _insertMember(db, 'm2', 'Jun', 1);
      final stream = StreamIterator(repo.watchMembers());
      expect(await stream.moveNext(), isTrue);
      expect(stream.current.map((m) => m.portionFactor), [1, 1]);

      // Either member may set either's — the repo takes the member id, not
      // "me".
      await repo.setPortionFactor('m2', 0.75);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current.map((m) => m.portionFactor), [1, 0.75]);
      await stream.cancel();

      // Nothing else on the row moved: the server grants UPDATE on
      // portion_factor + updated_at alone, and the local write matches.
      final row = await db.get(
        'SELECT display_name, sort_order FROM household_member WHERE id = ?',
        ['m2'],
      );
      expect(row['display_name'], 'Jun');
      expect(row['sort_order'], 1);
    });
  });

  group('weeks and entries', () {
    test('watchWeek is null until the first meal is planned', () async {
      expect(await repo.watchWeek(_thisWeek).first, isNull);
    });

    test('a meal planned from a pot not born yet is its birth: the group '
        'and the meal join one cooking', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final batch = await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1'],
      );
      await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 2,
        mealSlot: 'Lunch',
        recipeId: 'r1',
        eaterIds: ['m1'],
        cooking: batch,
      );
      final entries = (await repo.watchWeek(_thisWeek).first)!.entries;
      expect([for (final e in entries) e.cooking], [batch, batch]);
      final cooking = await db.get('SELECT id, made FROM cooking');
      expect((cooking['id'], cooking['made']), (batch, null));
    });

    test('a move keeps the meal in its cooking; copy last week carries it '
        'as a meal to cook', () async {
      await _insertRecipe(db, 'r1', 'Chili');
      await insertCooking(
        db,
        id: 'lo1',
        recipeId: 'r1',
        made: 2,
        place: 'freezer',
        since: '2026-08-20',
      );
      final meal = await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 4,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1'],
        cooking: 'lo1',
      );
      final last = (await repo.watchWeek(_lastWeek).first)!.entries.single;
      expect((last.id, last.cooking), (meal, 'lo1'));

      // A move is the same meal, whole: still eaten from the freezer.
      await repo.applyPlanChanges([
        PlanMove(last, weekStart: _lastWeek, dayOfWeek: 5, mealSlot: 'Lunch'),
      ]);
      final moved = (await repo.watchWeek(_lastWeek).first)!.entries.single;
      expect((moved.dayOfWeek, moved.cooking), (5, 'lo1'));

      // Next week the food may be gone: the copy is a meal to cook.
      expect((await repo.copyLastWeek(_thisWeek)).meals, 1);
      final copied = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(copied.recipeId, 'r1');
      expect(copied.cooking, isNull);
    });

    test('addEntry creates the week lazily and appears in watchWeek', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 3, // Thursday
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1', 'm2'],
      );

      final week = await repo.watchWeek(_thisWeek).first;
      expect(week, isNotNull);
      expect(week!.weekStart, _thisWeek);
      final entry = week.entries.single;
      expect(entry.recipeTitle, 'Curry');
      expect(entry.dayOfWeek, 3);
      expect(entry.mealSlot, 'Dinner');
      expect(entry.eaterIds, ['m1', 'm2']);
      // No override given → portions tracks the eater count.
      expect(entry.portions, isNull);
      expect(entry.portionsOrDefault, 2);

      // Exactly one week_plan row was created for the Monday key.
      final weeks = await db.getAll('SELECT week_start_date FROM week_plan');
      expect(weeks, hasLength(1));
      expect(weeks.single['week_start_date'], '2026-08-24');
    });

    test('addEntry stores a portions override', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1', 'm2'],
        portions: 5,
      );
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.portions, 5);
      expect(entry.portionsOrDefault, 5);
    });

    test('the week is addressed by the key it is handed', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      // Resolving a date into a week belongs to the household's WeekShape, so
      // the repository binds exactly the key it is given — a Monday household
      // and a Sunday one write into different weeks from the same Saturday.
      final saturday = DateTime.utc(2026, 8, 29);
      expect(WeekShape.monday.weekStartOf(saturday), _thisWeek);
      expect(WeekShape.sunday.weekStartOf(saturday), _thisWeekSunday);

      await repo.addEntry(
        weekStart: WeekShape.monday.weekStartOf(saturday),
        dayOfWeek: WeekShape.monday.offsetOf(saturday),
        mealSlot: 'Lunch',
        recipeId: 'r1',
        eaterIds: const [],
      );
      final week = await repo.watchWeek(_thisWeek).first;
      expect(week?.entries, hasLength(1));
      // Saturday is offset 5 of a Monday week — the byte-identical value the
      // Monday-only code stored.
      expect(week!.entries.single.dayOfWeek, 5);
      expect(await repo.watchWeek(_thisWeekSunday).first, isNull);
    });

    test('a Sunday household puts its Sunday meal at offset 0', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final sunday = DateTime.utc(2026, 8, 23);
      await repo.addEntry(
        weekStart: WeekShape.sunday.weekStartOf(sunday),
        dayOfWeek: WeekShape.sunday.offsetOf(sunday),
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const [],
      );
      // The meal the owner shops for on Sunday morning heads its own week,
      // instead of trailing the week that is ending.
      final week = await repo.watchWeek(_thisWeekSunday).first;
      expect(week?.weekStart, _thisWeekSunday);
      expect(week!.entries.single.dayOfWeek, 0);
      expect(WeekShape.sunday.keyOf(sunday), '2026-08-23');
      // And it is a different week from the Monday one that contains the same
      // date — nothing about the old week was touched.
      expect(await repo.watchWeek(_lastWeek).first, isNull);
    });

    test('a deleted recipe reads back with a null title', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const [],
      );
      await db.execute('UPDATE recipe SET deleted_at = ? WHERE id = ?', [
        DateTime.now().toUtc().toIso8601String(),
        'r1',
      ]);
      final week = await repo.watchWeek(_thisWeek).first;
      expect(week!.entries.single.recipeTitle, isNull);
    });

    test('watchWeek re-fires on add, setEaters, and remove', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final stream = StreamIterator(repo.watchWeek(_thisWeek));
      addTearDown(stream.cancel);

      expect(await stream.moveNext(), isTrue);
      expect(stream.current, isNull); // empty week

      final id = await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1'],
      );
      expect(await stream.moveNext(), isTrue);
      expect(stream.current!.entries.single.eaterIds, ['m1']);

      await repo.setEaters(id, ['m1', 'm2']);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current!.entries.single.eaterIds, ['m1', 'm2']);

      await repo.removeEntry(id);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current!.entries, isEmpty);
    });
  });

  group('copy last week', () {
    test(
      'mostRecentWeekBefore returns the latest earlier week with meals',
      () async {
        await _insertRecipe(db, 'r1', 'Curry');
        // An even earlier empty week must be skipped in favour of a later one
        // with meals; the current week is not "before" itself.
        await repo.addEntry(
          weekStart: _lastWeek,
          dayOfWeek: 1,
          mealSlot: 'Dinner',
          recipeId: 'r1',
          eaterIds: const ['m1'],
        );
        final source = await repo.mostRecentWeekBefore(_thisWeek);
        expect(source, isNotNull);
        expect(source!.weekStart, _lastWeek);
        expect(source.entries, hasLength(1));
      },
    );

    test('setPortions writes an override and can hand it back', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final id = await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1', 'm2'],
      );
      expect(
        (await repo.watchWeek(_thisWeek).first)!.entries.single.portions,
        isNull,
      );

      await repo.setPortions(id, 3);
      var entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.portions, 3);
      expect(entry.portionsOrDefault, 3);

      // Null is a real value — "track |eaters|" again, not "leave it alone".
      await repo.setPortions(id, null);
      entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.portions, isNull);
      expect(entry.portionsOrDefault, 2);
    });

    test('setMealSlot moves the meal to another slot on its day', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final id = await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1'],
      );

      await repo.setMealSlot(id, 'Lunch');
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.mealSlot, 'Lunch');
      // The day is not a field: the move is within the same day.
      expect(entry.dayOfWeek, 0);
    });

    test('copyLastWeek clones every meal into the current week', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await _insertRecipe(db, 'r2', 'Ragu');
      await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const ['m1', 'm2'],
      );
      await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 5,
        mealSlot: 'Lunch',
        recipeId: 'r2',
        eaterIds: const ['m1'],
      );

      final copied = (await repo.copyLastWeek(_thisWeek)).meals;
      expect(copied, 2);

      final week = await repo.watchWeek(_thisWeek).first;
      expect(week!.entries, hasLength(2));
      expect(week.entries.map((e) => e.recipeTitle).toSet(), {'Curry', 'Ragu'});
      // Eaters and slots survive the copy.
      final dinner = week.entries.firstWhere((e) => e.mealSlot == 'Dinner');
      expect(dinner.eaterIds, ['m1', 'm2']);
    });

    test(
      "copyLastWeek leaves last week's variant behind, and names it",
      () async {
        await _insertRecipe(db, 'r1', 'Slow-Cooker Beef Ragù');
        await repo.addEntry(
          weekStart: _lastWeek,
          dayOfWeek: 1,
          mealSlot: 'Dinner',
          recipeId: 'r1',
          eaterIds: ['m1'],
        );
        // A line of that recipe, and a change to it on LAST week.
        final now = DateTime.now().toUtc().toIso8601String();
        await db.execute(
          'INSERT INTO ingredient_group (id, household_id, recipe_id, '
          'sort_order, created_at, updated_at) VALUES (?, ?, ?, 0, ?, ?)',
          ['g1', 'h', 'r1', now, now],
        );
        await db.execute(
          'INSERT INTO recipe_line_item (id, household_id, group_id, '
          'ingredient_id, quantity, unit, sort_order, created_at, updated_at) '
          "VALUES (?, ?, ?, ?, 400, 'g', 0, ?, ?)",
          ['l1', 'h', 'g1', 'i1', now, now],
        );
        final variants = SqliteWeekVariantRepository(db, householdId: 'h');
        await variants.saveOverrides(
          _lastWeek,
          'r1',
          overrides: const [
            LineOverride(
              action: LineOverrideAction.exclude,
              recipeLineItemId: 'l1',
            ),
          ],
        );

        final result = await repo.copyLastWeek(_thisWeek);
        expect(result.meals, 1);
        expect(result.variantsLeftBehind, [
          (recipeTitle: 'Slow-Cooker Beef Ragù', changes: 1),
        ]);
        // Not copied is already the behaviour — this pins that it stays so.
        expect(await variants.loadOverrides(_thisWeek, 'r1'), isEmpty);
        expect(await variants.loadOverrides(_lastWeek, 'r1'), hasLength(1));
      },
    );

    test('a copy with no variant behind it reports none', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 1,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: ['m1'],
      );
      final result = await repo.copyLastWeek(_thisWeek);
      expect(result.meals, 1);
      expect(result.variantsLeftBehind, isEmpty);
    });

    group('copyLastWeek brings the optional ticks', () {
      late SqliteWeekVariantRepository variants;

      Future<void> line(
        String id,
        String recipe, {
        bool optional = true,
        String? sub,
      }) async {
        const at = '2026-01-01';
        await db.execute(
          'INSERT INTO ingredient_group (id, household_id, recipe_id, '
          'sort_order, created_at, updated_at) VALUES (?, ?, ?, 0, ?, ?)',
          ['g-$id', 'h', recipe, at, at],
        );
        await db.execute(
          'INSERT INTO recipe_line_item (id, household_id, group_id, '
          'ingredient_id, sub_recipe_id, quantity, unit, optional, '
          'sort_order, created_at, updated_at) '
          "VALUES (?, 'h', ?, ?, ?, 1, 'g', ?, 0, ?, ?)",
          [
            id,
            'g-$id',
            if (sub == null) 'i-$id' else null,
            sub,
            if (optional) 1 else 0,
            at,
            at,
          ],
        );
      }

      Future<String> plan(String recipe, DateTime week, {String? cooking}) =>
          repo.addEntry(
            weekStart: week,
            dayOfWeek: 1,
            mealSlot: 'Dinner',
            recipeId: recipe,
            eaterIds: ['m1'],
            cooking: cooking,
          );

      Future<void> tick(String recipe, String line, DateTime week) =>
          variants.setLineIncluded(week, recipe, line, included: true);

      Future<Map<String?, LineOverrideAction>> copied(String recipe) async => {
        for (final o in await variants.loadOverrides(_thisWeek, recipe))
          o.recipeLineItemId: o.action,
      };

      setUp(() async {
        variants = SqliteWeekVariantRepository(db, householdId: 'h');
        await _insertRecipe(db, 'curry', 'Curry');
        await line('lime', 'curry');
        await line('coriander', 'curry');
      });

      test('a tick is copied, an unticked one stays out', () async {
        await plan('curry', _lastWeek);
        await tick('curry', 'lime', _lastWeek);
        final result = await repo.copyLastWeek(_thisWeek);
        expect(await copied('curry'), {'lime': LineOverrideAction.include});
        expect(
          result.variantsLeftBehind,
          isEmpty,
          reason: 'a tick is copied, so it is not left behind',
        );
      });

      test(
        'beside an edit, only the edit is left behind and counted',
        () async {
          await line('rice', 'curry', optional: false);
          await plan('curry', _lastWeek);
          await variants.saveOverrides(
            _lastWeek,
            'curry',
            overrides: const [
              LineOverride(
                action: LineOverrideAction.include,
                recipeLineItemId: 'lime',
              ),
              LineOverride(
                action: LineOverrideAction.exclude,
                recipeLineItemId: 'rice',
              ),
            ],
          );
          final result = await repo.copyLastWeek(_thisWeek);
          expect(await copied('curry'), {'lime': LineOverrideAction.include});
          expect(result.variantsLeftBehind, [
            (recipeTitle: 'Curry', changes: 1),
          ]);
        },
      );

      test('a tick whose amount was edited comes as the tick alone', () async {
        await plan('curry', _lastWeek);
        await variants.saveOverrides(
          _lastWeek,
          'curry',
          overrides: const [
            LineOverride(
              action: LineOverrideAction.replace,
              recipeLineItemId: 'lime',
              ingredientId: 'i-lime',
              quantity: 3,
              unit: g,
            ),
          ],
        );
        await repo.copyLastWeek(_thisWeek);
        expect(await copied('curry'), {'lime': LineOverrideAction.include});
      });

      test('a meal from a pot brings the ticks it was cooked with', () async {
        final older = _lastWeek.subtract(const Duration(days: 7));
        final pot = await plan('curry', older);
        await plan('curry', _lastWeek, cooking: pot);
        await tick('curry', 'lime', older);
        await repo.copyLastWeek(_thisWeek);
        expect(await copied('curry'), {'lime': LineOverrideAction.include});
      });

      test(
        'a sub-recipe’s own ticks come with the dish that cooks it',
        () async {
          await _insertRecipe(db, 'raita', 'Raita');
          await line('mint', 'raita');
          await line('with-raita', 'curry', sub: 'raita');
          await plan('curry', _lastWeek);
          await tick('curry', 'with-raita', _lastWeek);
          await tick('raita', 'mint', _lastWeek);
          await repo.copyLastWeek(_thisWeek);
          expect(await copied('raita'), {'mint': LineOverrideAction.include});
        },
      );

      test('a tick left on a dish no longer planned stays behind', () async {
        await _insertRecipe(db, 'soup', 'Soup');
        await plan('soup', _lastWeek);
        await tick('curry', 'lime', _lastWeek);
        await repo.copyLastWeek(_thisWeek);
        expect(await copied('curry'), isEmpty);
      });

      test('what this week already says of a line stands', () async {
        await plan('curry', _lastWeek);
        await tick('curry', 'lime', _lastWeek);
        await variants.saveOverrides(
          _thisWeek,
          'curry',
          overrides: const [
            LineOverride(
              action: LineOverrideAction.exclude,
              recipeLineItemId: 'lime',
            ),
          ],
        );
        await repo.copyLastWeek(_thisWeek);
        expect(await copied('curry'), {'lime': LineOverrideAction.exclude});
      });

      test('copying twice writes each tick once', () async {
        await plan('curry', _lastWeek);
        await tick('curry', 'lime', _lastWeek);
        await repo.copyLastWeek(_thisWeek);
        await repo.copyLastWeek(_thisWeek);
        expect(await copied('curry'), hasLength(1));
      });
    });

    test('copyLastWeek is a no-op with no earlier week', () async {
      expect((await repo.copyLastWeek(_thisWeek)).meals, 0);
      expect(await repo.watchWeek(_thisWeek).first, isNull);
    });
  });

  group('watchLastPlanned — picker recency', () {
    test('maps each recipe to its most recent planned date', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await _insertRecipe(db, 'r2', 'Salad');
      await _insertRecipe(db, 'r3', 'Never planned');
      // Curry: last week Thursday AND this week Monday → the later wins.
      await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 3,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const [],
      );
      await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const [],
      );
      await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 5,
        mealSlot: 'Lunch',
        recipeId: 'r2',
        eaterIds: const [],
      );

      final last = await repo.watchLastPlanned().first;
      expect(last['r1'], DateTime.utc(2026, 8, 24)); // this week Monday
      expect(last['r2'], DateTime.utc(2026, 8, 22)); // last week Saturday
      expect(last.containsKey('r3'), isFalse);
    });

    test('a removed meal drops out of the recency map', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final entryId = await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const [],
      );
      expect(await repo.watchLastPlanned().first, contains('r1'));

      await repo.removeEntry(entryId);
      expect(await repo.watchLastPlanned().first, isEmpty);
    });
  });

  group('nextMealOf — what a cleared SERVES would leave unscaled', () {
    Future<void> plan(DateTime week, int day, String slot, String recipe) =>
        repo.addEntry(
          weekStart: week,
          dayOfWeek: day,
          mealSlot: slot,
          recipeId: recipe,
          eaterIds: const [],
        );

    test('is the first planned from that day on, that day included', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      await _insertRecipe(db, 'r2', 'Salad');
      await plan(_lastWeek, 3, 'Dinner', 'r1');
      await plan(_thisWeek, 4, 'Dinner', 'r1');
      await plan(_thisWeek, 1, 'Lunch', 'r1');
      await plan(_thisWeek, 0, 'Lunch', 'r2');

      final next = await repo.nextMealOf('r1', from: DateTime(2026, 8, 25, 21));
      expect(next?.day, DateTime.utc(2026, 8, 25));
      expect(next?.mealSlot, 'Lunch');

      final after = await repo.nextMealOf('r1', from: DateTime(2026, 8, 26));
      expect(after?.day, DateTime.utc(2026, 8, 28));
      expect(await repo.nextMealOf('r1', from: DateTime(2026, 8, 29)), isNull);
    });

    test('leaves out a meal taken off the plan', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final id = await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const [],
      );
      await repo.removeEntry(id);
      expect(await repo.nextMealOf('r1', from: _thisWeek), isNull);
    });
  });

  // --- A slot takes an ingredient (step 8.14) --------------------------------

  group('an ingredient meal', () {
    test('round-trips with its amount, its measure and its eaters', () async {
      await _insertIngredient(db, 'i1', 'Protein bar');
      await _insertMeasure(db, 'mz', 'i1', 'bar', 60);
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const ['m1', 'm2'],
        quantity: 1,
        unit: pieces,
        measureId: 'mz',
      );

      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.kind, PlanEntryKind.ingredient);
      expect(entry.recipeId, isNull);
      expect(entry.ingredientId, 'i1');
      expect(entry.title, 'Protein bar');
      expect(entry.quantity, 1);
      expect(entry.unit, pieces);
      expect(entry.measure!.label, 'bar');
      expect(entry.measure!.amount, 60);
      // It carries eaters and multiplies like any other entry (A-D3).
      expect(entry.eaterIds, ['m1', 'm2']);
      expect(entry.mealSlot, 'Snack');
    });

    test('carries the vocab row’s numbers so the week can weigh it', () async {
      await _insertIngredient(
        db,
        'i1',
        'Protein bar',
        macros: '{"kcal":350,"protein":33,"carb":30,"fat":11}',
        density: 1.1,
      );
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const [],
        quantity: 60,
        unit: g,
      );
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.nutrition!.macros!.kcal, 350);
      expect(entry.nutrition!.densityGPerMl, 1.1);
      expect(entry.nutrition!.basis, MacrosBasis.perG);
    });

    test('the piece weight rides along too, so a bare count weighs '
        '(ADR-0015)', () async {
      await _insertIngredient(
        db,
        'i1',
        'Protein bar',
        macros: '{"kcal":350,"protein":33,"carb":30,"fat":11}',
        pieceBasisAmount: 60,
      );
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const ['m1'],
        quantity: 2,
        unit: pieces,
      );
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.nutrition!.pieceBasisAmount, 60);

      // …and the number reaches the sum: 2 × 60 g of a 350 kcal/100 g bar.
      final macros = sumPlannedMacros([entry], summaryFor: (_) => null);
      expect(macros.excluded, isEmpty);
      expect(macros.total!.kcal, closeTo(420, 1e-9));
    });

    test(
      'with no piece weight the same bare count is left out, and named',
      () async {
        await _insertIngredient(
          db,
          'i1',
          'Protein bar',
          macros: '{"kcal":350,"protein":33,"carb":30,"fat":11}',
        );
        await repo.addIngredientEntry(
          weekStart: _thisWeek,
          dayOfWeek: 1,
          mealSlot: 'Snack',
          ingredientId: 'i1',
          eaterIds: const ['m1'],
          quantity: 2,
          unit: pieces,
        );
        final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
        expect(entry.nutrition!.pieceBasisAmount, isNull);

        final macros = sumPlannedMacros([entry], summaryFor: (_) => null);
        expect(macros.total, isNull);
        expect(macros.excluded.single.lineReason, MacroLineReason.needsWeight);
      },
    );

    test('a vocab row this device cannot see leaves the name AND the '
        'nutrition null — a different answer from a stub', () async {
      await _insertIngredient(db, 'i1', 'Protein bar');
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const [],
        quantity: 60,
        unit: g,
      );
      await db.execute(
        "UPDATE ingredient SET deleted_at = '2026-01-01T00:00:00Z' "
        "WHERE id = 'i1'",
      );
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.ingredientName, isNull);
      expect(entry.nutrition, isNull);
      expect(entry.kind, PlanEntryKind.ingredient);
    });

    test('an unknown persisted unit stays null rather than becoming '
        'pieces', () async {
      await _insertIngredient(db, 'i1', 'Protein bar');
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const [],
        quantity: 2,
        unit: g,
      );
      await db.execute("UPDATE plan_entry SET unit = 'scoop'");
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.unit, isNull);
    });

    test('copy last week copies the snack WITH its amount', () async {
      await _insertIngredient(db, 'i1', 'Protein bar');
      await _insertMeasure(db, 'mz', 'i1', 'bar', 60);
      await repo.addIngredientEntry(
        weekStart: _lastWeek,
        dayOfWeek: 2,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const ['m1'],
        quantity: 1,
        unit: pieces,
        measureId: 'mz',
      );

      expect((await repo.copyLastWeek(_thisWeek)).meals, 1);
      final copied = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(copied.ingredientId, 'i1');
      expect(copied.quantity, 1);
      expect(copied.unit, pieces);
      expect(copied.measureId, 'mz');
      expect(copied.eaterIds, ['m1']);
    });

    test(
      'it is NOT in the recipe recency map — that map is for dishes',
      () async {
        await _insertIngredient(db, 'i1', 'Protein bar');
        await repo.addIngredientEntry(
          weekStart: _thisWeek,
          dayOfWeek: 1,
          mealSlot: 'Snack',
          ingredientId: 'i1',
          eaterIds: const [],
          quantity: 60,
          unit: g,
        );
        expect(await repo.watchLastPlanned().first, isEmpty);
      },
    );

    test('the week watch re-fires when the vocab row is renamed', () async {
      await _insertIngredient(db, 'i1', 'Protein bar');
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: const [],
        quantity: 60,
        unit: g,
      );
      final stream = StreamIterator(repo.watchWeek(_thisWeek));
      addTearDown(stream.cancel);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current!.entries.single.ingredientName, 'Protein bar');

      // `ingredient` is a joined table of this watch's load path, so a rename
      // must re-fire it — the unselected-LEFT-JOIN trap in person.
      await db.execute(
        "UPDATE ingredient SET canonical_name = 'Protein flapjack' "
        "WHERE id = 'i1'",
      );
      expect(await stream.moveNext(), isTrue);
      expect(stream.current!.entries.single.ingredientName, 'Protein flapjack');
    });
  });

  // --- A slot takes a meal eaten OUT ---------------------------------------

  group('a meal eaten out', () {
    test('round-trips as its words, its figures and its eaters', () async {
      await repo.addOutEntry(
        weekStart: _thisWeek,
        dayOfWeek: 2,
        mealSlot: 'Lunch',
        label: 'Office lunch',
        eaterIds: const ['m1', 'm2'],
        macros: const Macros(kcal: 620, protein: 42, carb: 55, fat: 24),
      );

      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.kind, PlanEntryKind.out);
      expect(entry.recipeId, isNull);
      expect(entry.ingredientId, isNull);
      expect(entry.title, 'Office lunch');
      expect(entry.macros!.kcal, 620);
      expect(entry.macros!.protein, 42);
      expect(entry.macros!.fiber, isNull);
      // Nothing is bought, so nothing is measured.
      expect(entry.quantity, isNull);
      expect(entry.unit, isNull);
      expect(entry.measureId, isNull);
      expect(entry.eaterIds, ['m1', 'm2']);
      expect(entry.mealSlot, 'Lunch');
    });

    test('unstated figures round-trip as an absence, not a zero', () async {
      await repo.addOutEntry(
        weekStart: _thisWeek,
        dayOfWeek: 2,
        mealSlot: 'Lunch',
        label: 'Office lunch',
        eaterIds: const [],
      );

      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.kind, PlanEntryKind.out);
      expect(entry.macros, isNull);
    });

    test('the label is trimmed, and a blank one names nothing', () async {
      await repo.addOutEntry(
        weekStart: _thisWeek,
        dayOfWeek: 2,
        mealSlot: 'Lunch',
        label: '  Office lunch  ',
        eaterIds: const [],
      );
      final entry = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(entry.label, 'Office lunch');

      // The server's check refuses whitespace; the app keeps its side of that
      // bargain rather than writing a row it knows will be rejected.
      expect(
        () => repo.addOutEntry(
          weekStart: _thisWeek,
          dayOfWeek: 2,
          mealSlot: 'Lunch',
          label: '   ',
          eaterIds: const [],
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('copy last week carries it, figures and all', () async {
      await repo.addOutEntry(
        weekStart: _lastWeek,
        dayOfWeek: 2,
        mealSlot: 'Lunch',
        label: 'Office lunch',
        eaterIds: const ['m1'],
        macros: const Macros(
          kcal: 620,
          protein: 42,
          carb: 55,
          fat: 24,
          fiber: 6,
        ),
      );

      expect((await repo.copyLastWeek(_thisWeek)).meals, 1);
      final copied = (await repo.watchWeek(_thisWeek).first)!.entries.single;
      expect(copied.kind, PlanEntryKind.out);
      expect(copied.label, 'Office lunch');
      expect(copied.macros!.kcal, 620);
      expect(copied.macros!.fiber, 6);
      expect(copied.eaterIds, ['m1']);
    });

    test(
      'it is NOT in the recipe recency map — that map is for dishes',
      () async {
        await repo.addOutEntry(
          weekStart: _thisWeek,
          dayOfWeek: 2,
          mealSlot: 'Lunch',
          label: 'Office lunch',
          eaterIds: const [],
        );
        expect(await repo.watchLastPlanned().first, isEmpty);
      },
    );
  });

  group('a change set (an Ask card’s Confirm)', () {
    Future<PlanEntry> planned(String recipeId, int day) async {
      await repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: day,
        mealSlot: 'Dinner',
        recipeId: recipeId,
        eaterIds: ['m1', 'm2'],
        portions: 3,
      );
      final week = (await repo.watchWeek(_thisWeek).first)!;
      return week.entries.lastWhere((e) => e.dayOfWeek == day);
    }

    test('replaces, adds, moves and changes eaters in one write', () async {
      await _insertRecipe(db, 'r1', 'Ragù');
      await _insertRecipe(db, 'r2', 'Hamburger Helper');
      await _insertIngredient(db, 'i1', 'Yoghurt');
      final ragu = await planned('r1', 0);
      final curry = await planned('r1', 1);
      final out = await planned('r1', 4);

      await repo.applyPlanChanges([
        PlanRemove(ragu),
        PlanAdd(
          weekStart: _thisWeek,
          dayOfWeek: 0,
          mealSlot: 'Dinner',
          target: const PlanRecipeTarget('r2'),
          eaterIds: const ['m1', 'm2'],
        ),
        PlanAdd(
          weekStart: _nextWeekOf(_thisWeek),
          dayOfWeek: 2,
          mealSlot: 'Breakfast',
          target: const PlanIngredientTarget('i1'),
          eaterIds: const ['m1'],
        ),
        PlanMove(curry, weekStart: _thisWeek, dayOfWeek: 3, mealSlot: 'Lunch'),
        PlanSetEaters(out, const ['m2']),
      ]);

      final week = (await repo.watchWeek(_thisWeek).first)!;
      final byDay = {for (final e in week.entries) e.dayOfWeek: e};
      expect(byDay[0]!.recipeTitle, 'Hamburger Helper');
      expect(byDay.containsKey(1), isFalse);
      // The moved meal keeps its eaters and its portions.
      expect(byDay[3]!.mealSlot, 'Lunch');
      expect(byDay[3]!.eaterIds, ['m1', 'm2']);
      expect(byDay[3]!.portions, 3);
      expect(byDay[4]!.eaterIds, ['m2']);
      // An ingredient meal with no amount states none.
      final next = (await repo.watchWeek(_nextWeekOf(_thisWeek)).first)!;
      expect(next.entries.single.ingredientName, 'Yoghurt');
      expect(next.entries.single.quantity, isNull);
    });

    test(
      'a meal changed after the card was drawn refuses the whole set',
      () async {
        await _insertRecipe(db, 'r1', 'Ragù');
        final ragu = await planned('r1', 0);
        // Someone else's edit lands first.
        await repo.setEaters(ragu.id, ['m1']);

        await expectLater(
          repo.applyPlanChanges([
            PlanAdd(
              weekStart: _thisWeek,
              dayOfWeek: 5,
              mealSlot: 'Dinner',
              target: const PlanOutTarget('Pizza night'),
              eaterIds: const ['m1'],
            ),
            PlanRemove(ragu),
          ]),
          throwsA(isA<PlanChangedError>()),
        );
        // Not even the add before it was written.
        final week = (await repo.watchWeek(_thisWeek).first)!;
        expect(week.entries.single.id, ragu.id);
      },
    );

    test('a meal removed meanwhile refuses too', () async {
      await _insertRecipe(db, 'r1', 'Ragù');
      final ragu = await planned('r1', 0);
      await repo.removeEntry(ragu.id);
      await expectLater(
        repo.applyPlanChanges([
          PlanSetEaters(ragu, const ['m1']),
        ]),
        throwsA(isA<PlanChangedError>()),
      );
    });
  });

  test(
    'lastIngredientAmount is the latest meal of it that states one',
    () async {
      await _insertIngredient(db, 'i1', 'Skyr');
      expect(await repo.lastIngredientAmount('i1'), isNull);
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 0,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: ['m1'],
        quantity: 170,
        unit: g,
      );
      // A later meal with no amount says nothing about the usual one.
      await repo.addIngredientEntry(
        weekStart: _thisWeek,
        dayOfWeek: 1,
        mealSlot: 'Snack',
        ingredientId: 'i1',
        eaterIds: ['m1'],
      );
      final last = (await repo.lastIngredientAmount('i1'))!;
      expect(last.quantity, 170);
      expect(last.unit, g);
      expect(last.measureId, isNull);
    },
  );

  group('who ate it', () {
    final at = DateTime.utc(2026, 8, 26, 18, 42);

    Future<String> plannedDinner() async {
      await _insertRecipe(db, 'r1', 'Curry');
      return repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 2,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const ['m1', 'm2'],
      );
    }

    Future<PlanEntry> theMeal() async =>
        (await repo.watchWeek(_thisWeek).first)!.entries.single;

    test('a tick round-trips, and a second one moves the time', () async {
      final id = await plannedDinner();
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      expect((await theMeal()).eatenAt, {'m1': at.toLocal()});
      expect((await theMeal()).eatenBy, {'m1'});

      final later = at.add(const Duration(hours: 1));
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: later);
      expect((await theMeal()).eatenAt, {'m1': later.toLocal()});
      final rows = await db.getAll(
        'SELECT id FROM meal_eaten WHERE deleted_at IS NULL',
      );
      expect(rows, hasLength(1), reason: 'a re-time updates, never adds');
    });

    test('ticking never edits the plan', () async {
      final id = await plannedDinner();
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      final entry = await theMeal();
      expect(entry.eaterIds, ['m1', 'm2']);
      expect(entry.portions, isNull);
    });

    test('an untick soft-deletes every live row, duplicates too', () async {
      final id = await plannedDinner();
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      // A second device's offline tick of the same meal.
      final now = DateTime.now().toUtc().toIso8601String();
      await db.execute(
        'INSERT INTO meal_eaten (id, household_id, plan_entry_id, member_id, '
        'eaten_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        ['dup', 'h', id, 'm1', at.toIso8601String(), now, now],
      );
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: null);
      expect((await theMeal()).eatenAt, isEmpty);
    });

    test('duplicate ticks merge on read, the oldest row canonical', () async {
      final id = await plannedDinner();
      final early = at.subtract(const Duration(minutes: 30));
      await db.execute(
        'INSERT INTO meal_eaten (id, household_id, plan_entry_id, member_id, '
        'eaten_at, created_at, updated_at) VALUES '
        "(?, 'h', ?, 'm1', ?, '2026-08-26T19:00:00Z', '2026-08-26T19:00:00Z'), "
        "(?, 'h', ?, 'm1', ?, '2026-08-26T19:05:00Z', '2026-08-26T19:05:00Z')",
        ['old', id, early.toIso8601String(), 'new', id, at.toIso8601String()],
      );
      expect((await theMeal()).eatenAt, {'m1': early.toLocal()});
    });

    test('the week watch re-fires on a tick', () async {
      final id = await plannedDinner();
      final seen = expectLater(
        repo.watchWeek(_thisWeek).map((w) => w!.entries.single.eatenBy),
        emitsThrough({'m2'}),
      );
      await repo.setMealEaten(id, memberId: 'm2', eatenAt: at);
      await seen;
    });

    test('removing a meal and restoring it brings its ticks back', () async {
      final id = await plannedDinner();
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      await repo.removeEntry(id);
      expect((await repo.watchWeek(_thisWeek).first)!.entries, isEmpty);
      await repo.restoreEntry(id);
      final entry = await theMeal();
      expect(entry.id, id);
      expect(entry.eatenBy, {'m1'});
    });

    test('copy last week carries the plan, not who ate it', () async {
      await _insertRecipe(db, 'r1', 'Curry');
      final id = await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 2,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const ['m1'],
      );
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      await repo.copyLastWeek(_thisWeek);
      expect((await theMeal()).eatenAt, isEmpty);
    });
  });

  group('what a member had instead', () {
    final at = DateTime.utc(2026, 8, 26, 18, 42);

    Future<String> plannedDinner() async {
      await _insertRecipe(db, 'r1', 'Ragù');
      await _insertRecipe(db, 'r2', 'Curry');
      return repo.addEntry(
        weekStart: _thisWeek,
        dayOfWeek: 2,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const ['m1', 'm2'],
      );
    }

    Future<WeekPlan> theWeek() async =>
        (await repo.watchWeek(_thisWeek).first)!;

    test('hangs off the meal it replaced, never among the planned', () async {
      final id = await plannedDinner();
      await repo.setInstead(
        id,
        memberId: 'm1',
        meal: const InsteadOut('Pizza with work'),
      );
      final week = await theWeek();
      expect(week.entries, hasLength(1));
      final had = week.entries.single.had['m1']!;
      expect(had.label, 'Pizza with work');
      expect(had.eaterIds, ['m1']);
      expect(had.insteadOf, id);
      expect(had.eatenBy, {'m1'});
    });

    test('a second answer replaces the first; null takes it back', () async {
      final id = await plannedDinner();
      await repo.setInstead(id, memberId: 'm1', meal: const InsteadOut('A'));
      await repo.setInstead(
        id,
        memberId: 'm1',
        meal: const InsteadRecipe('r2'),
      );
      expect((await theWeek()).entries.single.had['m1']!.recipeTitle, 'Curry');
      await repo.setInstead(id, memberId: 'm1', meal: null);
      expect((await theWeek()).entries.single.had, isEmpty);
    });

    test('having something else takes back the tick, and a tick takes back '
        'what was had', () async {
      final id = await plannedDinner();
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      await repo.setInstead(id, memberId: 'm1', meal: const InsteadOut('A'));
      var meal = (await theWeek()).entries.single;
      expect(meal.eatenAt, isEmpty);
      expect(meal.had.keys, ['m1']);

      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      meal = (await theWeek()).entries.single;
      expect(meal.had, isEmpty);
      expect(meal.eatenBy, {'m1'});
    });

    test('its time is moved like a tick, on the substitute, and leaves the '
        'planned meal unticked', () async {
      final id = await plannedDinner();
      await repo.setInstead(id, memberId: 'm1', meal: const InsteadOut('A'));
      var meal = (await theWeek()).entries.single;
      await repo.setMealEaten(meal.had['m1']!.id, memberId: 'm1', eatenAt: at);
      meal = (await theWeek()).entries.single;
      expect(meal.had['m1']!.eatenAt, {'m1': at.toLocal()});
      expect(meal.eatenAt, isEmpty);
      expect(meal.had.keys, ['m1']);
    });

    test('the other phone\u2019s answer, arriving by sync, reads on the '
        'watched week beside this phone\u2019s tick', () async {
      final id = await plannedDinner();
      await repo.setMealEaten(id, memberId: 'm1', eatenAt: at);
      final seen = repo.watchWeek(_thisWeek).map((w) => w!.entries.single);
      final answered = expectLater(
        seen,
        emitsThrough(
          predicate<PlanEntry>(
            (e) => e.eatenBy.contains('m1') && e.had.keys.contains('m2'),
          ),
        ),
      );
      // The partner's substitute as sync writes it: a plan_entry row under
      // the same week, its one eater the partner, pointing at the meal.
      final parent = await db.get(
        'SELECT week_plan_id FROM plan_entry WHERE id = ?',
        [id],
      );
      await db.execute(
        'INSERT INTO plan_entry (id, household_id, week_plan_id, day_of_week, '
        'meal_slot, label, eaters, instead_of, sort_order, created_at, '
        "updated_at) VALUES ('s2', 'h', ?, 2, 'Dinner', 'Toast', "
        "'[\"m2\"]', ?, 0, '2026-08-26T19:00:00Z', '2026-08-26T19:00:00Z')",
        [parent['week_plan_id'], id],
      );
      await answered;
      final meal = (await theWeek()).entries.single;
      expect(meal.had['m2']!.label, 'Toast');
      expect(meal.eatenBy, {'m1'});
    });

    test('one member\u2019s answer leaves the other\u2019s alone', () async {
      final id = await plannedDinner();
      await repo.setInstead(id, memberId: 'm1', meal: const InsteadOut('A'));
      await repo.setInstead(id, memberId: 'm2', meal: const InsteadOut('B'));
      await repo.setInstead(id, memberId: 'm1', meal: null);
      expect((await theWeek()).entries.single.had.keys, ['m2']);
    });

    test(
      'an Ask card says it in its one transaction, or refuses whole',
      () async {
        final id = await plannedDinner();
        final meal = (await theWeek()).entries.single;
        await repo.applyPlanChanges([
          PlanHadInstead(meal, memberId: 'm1', meal: const InsteadOut('Pizza')),
        ]);
        expect((await theWeek()).entries.single.had['m1']!.label, 'Pizza');

        // Drawn from the meal as it was; the eaters have changed since.
        await repo.setEaters(id, const ['m1']);
        await expectLater(
          repo.applyPlanChanges([
            PlanHadInstead(
              meal,
              memberId: 'm1',
              meal: const InsteadOut('Soup'),
            ),
          ]),
          throwsA(isA<PlanChangedError>()),
        );
        expect((await theWeek()).entries.single.had['m1']!.label, 'Pizza');
      },
    );

    test('is not planned: not in the recency map, not copied', () async {
      await _insertRecipe(db, 'r1', 'Ragù');
      await _insertRecipe(db, 'r2', 'Curry');
      final id = await repo.addEntry(
        weekStart: _lastWeek,
        dayOfWeek: 2,
        mealSlot: 'Dinner',
        recipeId: 'r1',
        eaterIds: const ['m1'],
      );
      await repo.setInstead(
        id,
        memberId: 'm1',
        meal: const InsteadRecipe('r2'),
      );
      expect((await repo.watchLastPlanned().first).keys, ['r1']);
      final copied = await repo.copyLastWeek(_thisWeek);
      expect(copied.meals, 1);
      final week = await theWeek();
      expect(week.entries.single.recipeId, 'r1');
      expect(week.entries.single.had, isEmpty);
    });
  });
}

DateTime _nextWeekOf(DateTime weekStart) =>
    weekStart.add(const Duration(days: 7));
