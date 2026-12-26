/// [PlanningRepository] over the local PowerSync SQLite.
///
/// Writes are targeted INSERT/UPDATE, never `INSERT ... ON CONFLICT`, which
/// PowerSync's view-backed local tables reject. Deletes are soft. The one write
/// to a server-owned table is `household_member.portion_factor`.
library;

import 'dart:convert';

import 'package:sqlite3/common.dart' show Row;
import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../../../core/units/macros.dart';
import '../../../core/units/measure.dart';
import '../../../core/units/units.dart';
import '../../../core/week_shape.dart';
import '../../cook_plan/data/cooking_store.dart'
    show cookingForPick, ensureCookingFor, joinUncookedCooking, loadBuyWeeks;
import '../../cook_plan/data/made_batch_repository_impl.dart'
    show finishMadeBatch, insertMadeBatch;
import '../../ingredients/domain/default_amount.dart';
import '../domain/plan_change.dart';
import '../domain/planning.dart';
import '../domain/planning_repository.dart';
import 'week_variant_repository_impl.dart' show copyOptionalTicksIn;

const _uuid = Uuid();

/// The id of the copy of the feast or feast dish [sourceId] in the week
/// [targetWeekKey]: the same on every phone, so two copies at once are one.
String copiedFeastRowId(String sourceId, String targetWeekKey) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_copy:$sourceId:$targetWeekKey');

class SqlitePlanningRepository implements PlanningRepository {
  const SqlitePlanningRepository(
    this._db, {
    required String householdId,
    DateTime Function() clock = DateTime.now,
  }) : _householdId = householdId,
       _clock = clock;

  final SqliteConnection _db;

  /// The household stamped on rows this repo writes.
  final String _householdId;

  /// The wall clock: which meals of a cooking a tick finds behind us.
  final DateTime Function() _clock;

  /// The ISO date (YYYY-MM-DD) of the week's first day.
  String _weekKey(DateTime weekStart) => isoDateOf(weekStart);

  @override
  Stream<WeekPlan?> watchWeek(DateTime weekStart) {
    final key = _weekKey(weekStart);
    // Reference every table [_loadWeek] reads so PowerSync re-fires on any
    // change. Each joined table must contribute a selected column: SQLite omits
    // an unused LEFT JOIN, and the watch then misses that table.
    return _db
        .watch(
          'SELECT wp.id, pe.id, r.title, i.canonical_name, im.label, me.id, '
          'c.id '
          'FROM week_plan wp '
          'LEFT JOIN plan_entry pe '
          'ON pe.week_plan_id = wp.id AND pe.deleted_at IS NULL '
          'LEFT JOIN recipe r ON r.id = pe.recipe_id '
          // Who ate each meal re-fires the week too.
          'LEFT JOIN meal_eaten me ON me.plan_entry_id = pe.id '
          // Whether a pot was bought, and so whose variant it holds.
          'LEFT JOIN cooking c ON c.id = pe.cooking '
          // An ingredient meal's vocab row and measure are read too, so both
          // contribute a column.
          'LEFT JOIN ingredient i ON i.id = pe.ingredient_id '
          'LEFT JOIN ingredient_measure im ON im.id = pe.measure_id '
          'WHERE wp.week_start_date = ? AND wp.deleted_at IS NULL LIMIT 1',
          parameters: [key],
        )
        .asyncMap((_) => _loadWeek(key));
  }

  Future<WeekPlan?> _loadWeek(String weekKey) async {
    final wp = await _db.getOptional(
      'SELECT id, week_start_date, label FROM week_plan '
      'WHERE week_start_date = ? AND deleted_at IS NULL LIMIT 1',
      [weekKey],
    );
    if (wp == null) return null;
    return _assembleWeek(wp);
  }

  /// Loads a week's entries (with recipe titles) and builds the aggregate.
  Future<WeekPlan> _assembleWeek(Row wp) async {
    final id = wp['id'] as String;
    final entryRows = await _db.getAll(
      'SELECT pe.id, pe.day_of_week, pe.meal_slot, pe.recipe_id, pe.eaters, '
      'pe.portions, pe.ingredient_id, pe.quantity, pe.unit, pe.measure_id, '
      // `pe.macros` is aliased: it is per portion as stated, while the vocab
      // row's `macros` below is per 100 of a basis.
      'pe.label, pe.macros AS stated_macros, pe.instead_of, pe.cooking, '
      'pe.created_at, pe.feast_id, '
      'r.title AS recipe_title, i.canonical_name AS ingredient_name, '
      'i.macros, i.density_g_per_ml, i.piece_basis_amount, '
      'im.label AS measure_label, im.basis_amount AS measure_amount, '
      'i.macros_basis AS measure_basis, im.sort_order AS measure_sort, '
      'im.source AS measure_source '
      'FROM plan_entry pe '
      'LEFT JOIN recipe r ON r.id = pe.recipe_id AND r.deleted_at IS NULL '
      // An ingredient meal's vocab row and measure. An unsynced or deleted row
      // leaves the name null.
      'LEFT JOIN ingredient i '
      'ON i.id = pe.ingredient_id AND i.deleted_at IS NULL '
      'LEFT JOIN ingredient_measure im '
      'ON im.id = pe.measure_id AND im.deleted_at IS NULL '
      'WHERE pe.week_plan_id = ? AND pe.deleted_at IS NULL '
      'ORDER BY pe.day_of_week, pe.sort_order, pe.created_at',
      [id],
    );
    final eaten = await _eatenIn(id);
    // A substitute is never one of the week's planned meals: it hangs off the
    // meal it replaced, under its one eater, so every derivation that walks
    // `entries` — macros, cost, the picker, Ask, a copy — skips it.
    final planned = <PlanEntry>[];
    final had = <String, Map<String, PlanEntry>>{};
    for (final e in entryRows) {
      final entry = _entryFrom(e);
      final insteadOf = e['instead_of'] as String?;
      if (insteadOf == null) {
        planned.add(entry.copyWith(eatenAt: eaten[entry.id] ?? const {}));
      } else {
        for (final m in entry.eaterIds) {
          // Oldest wins, as for ticks: rows come in creation order.
          (had[insteadOf] ??= {}).putIfAbsent(
            m,
            // A substitute's own time, once its member gave one.
            () => entry.copyWith(
              insteadOf: insteadOf,
              eatenAt: eaten[entry.id] ?? const {},
            ),
          );
        }
      }
    }
    final weekKey = wp['week_start_date'] as String;
    final buyWeeks = await loadBuyWeeks(_db, {
      for (final e in planned) ?e.cooking,
    });
    return WeekPlan(
      id: id,
      // Parsed as a UTC date-only value so it equals the shape's week start.
      weekStart: DateTime.parse('${wp['week_start_date']}T00:00:00Z'),
      label: wp['label'] as String?,
      entries: [
        for (final e in planned)
          _cookedIn(e, weekKey, buyWeeks).copyWith(had: had[e.id] ?? const {}),
      ],
    );
  }

  /// [meal] with the week that cooked it, where that is not [weekKey].
  PlanEntry _cookedIn(
    PlanEntry meal,
    String weekKey,
    Map<String, String?> buyWeeks,
  ) {
    final cooking = meal.cooking;
    if (cooking == null || !buyWeeks.containsKey(cooking)) return meal;
    final week = buyWeeks[cooking];
    return meal.copyWith(
      boughtNowhere: week == null,
      cookedInWeek: week == weekKey ? null : week,
    );
  }

  /// Who ate each meal of the week [weekPlanId]: entry id → member id → when.
  /// Duplicate live rows (two offline ticks) merge here, oldest canonical.
  Future<Map<String, Map<String, DateTime>>> _eatenIn(String weekPlanId) async {
    final rows = await _db.getAll(
      'SELECT me.plan_entry_id, me.member_id, me.eaten_at '
      'FROM meal_eaten me '
      'JOIN plan_entry pe ON pe.id = me.plan_entry_id '
      'WHERE pe.week_plan_id = ? AND me.deleted_at IS NULL '
      'ORDER BY me.created_at DESC',
      [weekPlanId],
    );
    final out = <String, Map<String, DateTime>>{};
    for (final r in rows) {
      final at = DateTime.tryParse(r['eaten_at'] as String? ?? '');
      if (at == null) continue;
      // Newest first, so the oldest row is written last and wins.
      (out[r['plan_entry_id'] as String] ??= {})[r['member_id'] as String] = at
          .toLocal();
    }
    return out;
  }

  /// One [PlanEntry] from a row of [_assembleWeek]'s SELECT. An unknown unit id
  /// stays null, never a `pieces` fallback a total could sum.
  PlanEntry _entryFrom(Row e) => PlanEntry(
    id: e['id'] as String,
    dayOfWeek: e['day_of_week'] as int,
    mealSlot: e['meal_slot'] as String,
    recipeId: e['recipe_id'] as String?,
    recipeTitle: e['recipe_title'] as String?,
    ingredientId: e['ingredient_id'] as String?,
    ingredientName: e['ingredient_name'] as String?,
    label: e['label'] as String?,
    // Null for absent or malformed figures: nothing was stated.
    macros: Macros.tryParse(e['stated_macros'] as String?),
    quantity: (e['quantity'] as num?)?.toDouble(),
    unit: unitById(e['unit'] as String? ?? ''),
    measureId: e['measure_id'] as String?,
    measure: _toMeasure(e),
    // Gated on the joined row, not on `pe.ingredient_id`: an unseen vocab row
    // leaves nutrition null, which reads differently from a present stub.
    nutrition: e['ingredient_name'] == null
        ? null
        : (
            // Null for absent or malformed macros: the row is a stub.
            macros: Macros.tryParse(e['macros'] as String?),
            basis: MacrosBasis.fromDb(e['measure_basis'] as String?),
            densityGPerMl: (e['density_g_per_ml'] as num?)?.toDouble(),
            pieceBasisAmount: (e['piece_basis_amount'] as num?)?.toDouble(),
          ),
    eaterIds: (jsonDecode(e['eaters'] as String? ?? '[]') as List)
        .cast<String>(),
    portions: e['portions'] as int?,
    cooking: e['cooking'] as String?,
    feastId: e['feast_id'] as String?,
    createdAt: DateTime.tryParse(e['created_at'] as String? ?? '')?.toLocal(),
  );

  /// The row's resolved [Measure], or null when the entry has none or its
  /// measure row is missing. The basis is the measured ingredient's own
  /// `macros_basis` (ADR-0008).
  Measure? _toMeasure(Row row) {
    final id = row['measure_id'] as String?;
    final label = row['measure_label'] as String?;
    final amount = (row['measure_amount'] as num?)?.toDouble();
    if (id == null || label == null || amount == null) return null;
    return Measure(
      id: id,
      label: label,
      amount: amount,
      basis: MacrosBasis.fromDb(row['measure_basis'] as String?),
      sortOrder: (row['measure_sort'] as int?) ?? 0,
      source: row['measure_source'] as String?,
    );
  }

  @override
  Future<WeekPlan?> mostRecentWeekBefore(DateTime weekStart) async {
    final wp = await _db.getOptional(
      'SELECT id, week_start_date, label FROM week_plan '
      'WHERE week_start_date < ? AND deleted_at IS NULL '
      'ORDER BY week_start_date DESC LIMIT 1',
      [_weekKey(weekStart)],
    );
    if (wp == null) return null;
    final week = await _assembleWeek(wp);
    // Skip empty weeks — an earlier week worth copying/showing has meals.
    return week.entries.isEmpty ? null : week;
  }

  // The same SELECT as [loadMembers], written out: the watch-coverage
  // structural test reads the literal after `.watch(`.
  @override
  Stream<List<Member>> watchMembers() => _db
      .watch(
        'SELECT id, display_name, portion_factor, here '
        'FROM household_member '
        'WHERE deleted_at IS NULL '
        'ORDER BY sort_order, display_name',
      )
      .map(_membersFrom);

  @override
  Future<void> setPortionFactor(String memberId, double factor) async {
    await _db.execute(
      'UPDATE household_member SET portion_factor = ?, updated_at = ? '
      'WHERE id = ?',
      [factor, _now(), memberId],
    );
  }

  @override
  Stream<Map<String, DateTime>> watchLastPlanned() => _db
      .watch(
        'SELECT pe.recipe_id, '
        "MAX(date(wp.week_start_date, '+' || pe.day_of_week || ' days')) AS d "
        'FROM plan_entry pe '
        'JOIN week_plan wp ON wp.id = pe.week_plan_id '
        'AND wp.deleted_at IS NULL '
        // Planned recipe meals only: this feeds the recipe picker's "last
        // planned", and what was had instead was not planned.
        'WHERE pe.deleted_at IS NULL AND pe.recipe_id IS NOT NULL '
        'AND pe.instead_of IS NULL '
        'GROUP BY pe.recipe_id',
      )
      .map(
        (rows) => {
          for (final r in rows)
            if (r['d'] != null)
              // Bare 'YYYY-MM-DD' → a UTC date-only value, like _weekKey.
              r['recipe_id'] as String: DateTime.parse('${r['d']}T00:00:00Z'),
        },
      );

  @override
  Future<NextMeal?> nextMealOf(
    String recipeId, {
    required DateTime from,
  }) async {
    final row = await _db.getOptional(
      "SELECT date(wp.week_start_date, '+' || pe.day_of_week || ' days') AS d, "
      'pe.meal_slot '
      'FROM plan_entry pe '
      'JOIN week_plan wp ON wp.id = pe.week_plan_id '
      'AND wp.deleted_at IS NULL '
      'WHERE pe.deleted_at IS NULL AND pe.recipe_id = ? '
      'AND pe.instead_of IS NULL AND d >= ? '
      'ORDER BY d, pe.sort_order LIMIT 1',
      [recipeId, isoDateOf(from)],
    );
    return row == null
        ? null
        : (
            day: DateTime.parse('${row['d']}T00:00:00Z'),
            mealSlot: row['meal_slot'] as String,
          );
  }

  /// Returns the id of the week beginning [weekKey], creating it if absent.
  Future<String> _getOrCreateWeek(SqliteWriteContext tx, String weekKey) =>
      getOrCreateWeekPlan(tx, weekKey: weekKey, householdId: _householdId);

  @override
  Future<String> addEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String recipeId,
    required List<String> eaterIds,
    int? portions,
    String? cooking,
  }) => _insertEntry(
    weekStart: weekStart,
    dayOfWeek: dayOfWeek,
    mealSlot: mealSlot,
    recipeId: recipeId,
    eaterIds: eaterIds,
    portions: portions,
    cooking: cooking,
  );

  @override
  Future<String> addIngredientEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String ingredientId,
    required List<String> eaterIds,
    double? quantity,
    Unit? unit,
    String? measureId,
    int? portions,
  }) => _insertEntry(
    weekStart: weekStart,
    dayOfWeek: dayOfWeek,
    mealSlot: mealSlot,
    ingredientId: ingredientId,
    eaterIds: eaterIds,
    portions: portions,
    quantity: quantity,
    unit: unit?.id,
    measureId: measureId,
  );

  @override
  Future<String> addOutEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String label,
    required List<String> eaterIds,
    Macros? macros,
    int? portions,
  }) => _insertEntry(
    weekStart: weekStart,
    dayOfWeek: dayOfWeek,
    mealSlot: mealSlot,
    label: label.trim(),
    macros: macros,
    eaterIds: eaterIds,
    portions: portions,
  );

  /// The one INSERT every add path shares. Exactly one of [recipeId] /
  /// [ingredientId] / [label] is set (the server's `plan_entry_target_xor`).
  Future<String> _insertEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required List<String> eaterIds,
    String? recipeId,
    String? ingredientId,
    String? label,
    Macros? macros,
    double? quantity,
    String? unit,
    String? measureId,
    int? portions,
    String? cooking,
  }) async {
    assert(
      [recipeId, ingredientId, label].where((t) => t != null).length == 1,
      'a plan entry names a recipe, an ingredient OR a label (the XOR)',
    );
    assert(
      label == null || label.isNotEmpty,
      'a blank label names nothing (the server refuses it)',
    );
    final id = _uuid.v4();
    await _db.writeTransaction((tx) async {
      // The first pick from a pot not born yet is its birth.
      final today = _clock();
      final pot = cooking == null
          ? null
          : await cookingForPick(
              tx,
              cooking,
              householdId: _householdId,
              today: DateTime(today.year, today.month, today.day),
            );
      await _insertIn(
        tx,
        id: id,
        weekKey: _weekKey(weekStart),
        dayOfWeek: dayOfWeek,
        mealSlot: mealSlot,
        eaters: jsonEncode(eaterIds),
        recipeId: recipeId,
        ingredientId: ingredientId,
        label: label,
        // The local table holds jsonb as TEXT; the connector decodes it on
        // upload (`jsonbColumnsByTable`).
        macros: macros == null ? null : jsonEncode(macros.toJson()),
        quantity: quantity,
        unit: unit,
        measureId: measureId,
        portions: portions,
        cooking: pot,
      );
    });
    return id;
  }

  /// The INSERT inside a transaction: the week is created if absent, and the
  /// meal goes last on its day.
  Future<void> _insertIn(
    SqliteWriteContext tx, {
    required String id,
    required String weekKey,
    required int dayOfWeek,
    required String mealSlot,
    required String eaters,
    String? recipeId,
    String? ingredientId,
    String? label,
    String? macros,
    double? quantity,
    String? unit,
    String? measureId,
    int? portions,
    String? cooking,
  }) async {
    final now = _now();
    final weekId = await _getOrCreateWeek(tx, weekKey);
    final orderRow = await tx.get(
      'SELECT COALESCE(MAX(sort_order), -1) AS m FROM plan_entry '
      'WHERE week_plan_id = ? AND day_of_week = ?',
      [weekId, dayOfWeek],
    );
    final order = (orderRow['m'] as int) + 1;
    await tx.execute(
      'INSERT INTO plan_entry (id, household_id, week_plan_id, day_of_week, '
      'meal_slot, recipe_id, ingredient_id, label, macros, quantity, unit, '
      'measure_id, eaters, portions, cooking, sort_order, created_at, '
      'updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        _householdId,
        weekId,
        dayOfWeek,
        mealSlot.trim(),
        recipeId,
        ingredientId,
        label,
        macros,
        quantity,
        unit,
        measureId,
        eaters,
        portions,
        cooking,
        order,
        now,
        now,
      ],
    );
  }

  @override
  Future<void> setEaters(String entryId, List<String> eaterIds) async {
    await _db.execute(
      'UPDATE plan_entry SET eaters = ?, updated_at = ? WHERE id = ?',
      [jsonEncode(eaterIds), _now(), entryId],
    );
  }

  @override
  Future<void> setPortions(String entryId, int? portions) async {
    await _db.execute(
      'UPDATE plan_entry SET portions = ?, updated_at = ? WHERE id = ?',
      [portions, _now(), entryId],
    );
  }

  @override
  Future<void> cookFreshInstead(String entryId) async {
    await _db.execute(
      'UPDATE plan_entry SET cooking = NULL, updated_at = ? WHERE id = ?',
      [_now(), entryId],
    );
  }

  @override
  Future<void> eatFromLeftoverAgain(
    String entryId, {
    required String cooking,
  }) async {
    await _db.execute(
      'UPDATE plan_entry SET cooking = ?, updated_at = ? WHERE id = ?',
      [cooking, _now(), entryId],
    );
  }

  @override
  Future<void> setMealSlot(String entryId, String mealSlot) async {
    await _db.execute(
      'UPDATE plan_entry SET meal_slot = ?, updated_at = ? WHERE id = ?',
      [mealSlot, _now(), entryId],
    );
  }

  @override
  Future<void> removeEntry(String entryId) async {
    final now = _now();
    await _db.execute(
      'UPDATE plan_entry SET deleted_at = ?, updated_at = ? WHERE id = ?',
      [now, now, entryId],
    );
  }

  @override
  Future<void> restoreEntry(String entryId) async {
    await _db.execute(
      'UPDATE plan_entry SET deleted_at = NULL, updated_at = ? WHERE id = ?',
      [_now(), entryId],
    );
  }

  @override
  Future<void> setMealEaten(
    String entryId, {
    required String memberId,
    required DateTime? eatenAt,
  }) async {
    final now = _now();
    await _db.writeTransaction((tx) async {
      if (eatenAt == null) {
        // Every live row, so an offline duplicate is unticked too.
        await tx.execute(
          'UPDATE meal_eaten SET deleted_at = ?, updated_at = ? '
          'WHERE plan_entry_id = ? AND member_id = ? AND deleted_at IS NULL',
          [now, now, entryId, memberId],
        );
        return;
      }
      // Eating the meal is not having something else.
      await _dropInstead(tx, entryId, memberId, now);
      // Before the tick lands the pot is still not cooked: a meal of its
      // week grouped with it joins it now, and is made with it.
      await joinUncookedCooking(tx, entryId);
      final at = eatenAt.toUtc().toIso8601String();
      final live = await tx.getOptional(
        'SELECT id FROM meal_eaten '
        'WHERE plan_entry_id = ? AND member_id = ? AND deleted_at IS NULL '
        'ORDER BY created_at LIMIT 1',
        [entryId, memberId],
      );
      if (live != null) {
        await tx.execute(
          'UPDATE meal_eaten SET eaten_at = ?, updated_at = ? WHERE id = ?',
          [at, now, live['id']],
        );
      } else {
        await tx.execute(
          'INSERT INTO meal_eaten (id, household_id, plan_entry_id, '
          'member_id, eaten_at, created_at, updated_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [_uuid.v4(), _householdId, entryId, memberId, at, now, now],
        );
      }
      // A tick is the cooking's birth, or fixes what it made: an untick
      // needs no write, since "cooked" is read off the ticks.
      final today = _clock();
      await ensureCookingFor(
        tx,
        entryId,
        householdId: _householdId,
        today: DateTime(today.year, today.month, today.day),
      );
    });
  }

  @override
  Future<void> setInstead(
    String entryId, {
    required String memberId,
    required InsteadMeal? meal,
  }) => _db.writeTransaction(
    (tx) => _setInsteadIn(tx, entryId, memberId, meal, _now()),
  );

  /// [setInstead] inside a transaction, shared with an Ask card's
  /// [PlanHadInstead].
  Future<void> _setInsteadIn(
    SqliteWriteContext tx,
    String entryId,
    String memberId,
    InsteadMeal? meal,
    String now,
  ) async {
    // Whatever they had before goes: one substitute per member per meal.
    await _dropInstead(tx, entryId, memberId, now);
    if (meal == null) return;

    // Having something else is not having eaten the meal.
    await tx.execute(
      'UPDATE meal_eaten SET deleted_at = ?, updated_at = ? '
      'WHERE plan_entry_id = ? AND member_id = ? AND deleted_at IS NULL',
      [now, now, entryId, memberId],
    );
    final parent = await tx.get(
      'SELECT week_plan_id, day_of_week, meal_slot FROM plan_entry '
      'WHERE id = ?',
      [entryId],
    );
    final (recipeId, ingredientId, label) = switch (meal) {
      InsteadRecipe(:final recipeId) => (recipeId, null, null),
      InsteadIngredient(:final ingredientId) => (null, ingredientId, null),
      InsteadOut(:final label) => (null, null, label.trim()),
    };
    final ingredient = meal is InsteadIngredient ? meal : null;
    final stated = meal is InsteadOut ? meal.macros : null;
    // jsonb as TEXT, as `_insertEntry` writes it.
    final statedJson = stated == null ? null : jsonEncode(stated.toJson());
    await tx.execute(
      'INSERT INTO plan_entry (id, household_id, week_plan_id, day_of_week, '
      'meal_slot, recipe_id, ingredient_id, label, macros, quantity, unit, '
      'measure_id, eaters, instead_of, sort_order, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)',
      [
        _uuid.v4(),
        _householdId,
        parent['week_plan_id'],
        parent['day_of_week'],
        parent['meal_slot'],
        recipeId,
        ingredientId,
        label,
        statedJson,
        ingredient?.quantity,
        ingredient?.unit?.id,
        ingredient?.measureId,
        jsonEncode([memberId]),
        entryId,
        now,
        now,
      ],
    );
  }

  /// Soft-deletes what [memberId] had instead of [entryId], duplicates too.
  Future<void> _dropInstead(
    SqliteWriteContext tx,
    String entryId,
    String memberId,
    String now,
  ) async {
    final rows = await tx.getAll(
      'SELECT id, eaters FROM plan_entry '
      'WHERE instead_of = ? AND deleted_at IS NULL',
      [entryId],
    );
    for (final r in rows) {
      final eaters = (jsonDecode(r['eaters'] as String? ?? '[]') as List)
          .cast<String>();
      if (!eaters.contains(memberId)) continue;
      await tx.execute(
        'UPDATE plan_entry SET deleted_at = ?, updated_at = ? WHERE id = ?',
        [now, now, r['id']],
      );
    }
  }

  @override
  Future<CopyLastWeekResult> copyLastWeek(DateTime weekStart) async {
    final source = await mostRecentWeekBefore(weekStart);
    if (source == null) {
      return (meals: 0, variantsLeftBehind: const <VariantLeftBehind>[]);
    }
    final key = _weekKey(weekStart);
    final now = _now();
    await _db.writeTransaction((tx) async {
      final weekId = await _getOrCreateWeek(tx, key);
      final entries = source.entries;
      // A feast is copied as a feast: its row, then its dishes pointing at
      // the copy. Null where the copy already stands, so its dishes stay as
      // they are too.
      final feasts = await _copyFeastsIn(
        tx,
        sourceWeekId: source.id,
        targetKey: key,
        targetWeekId: weekId,
        now: now,
      );
      for (var i = 0; i < entries.length; i++) {
        final e = entries[i];
        final feast = e.feastId;
        final String? feastCopy;
        if (feast != null && feasts.containsKey(feast)) {
          feastCopy = feasts[feast];
          if (feastCopy == null) continue;
        } else {
          feastCopy = null;
        }
        final stated = e.macros;
        final values = [
          _householdId,
          weekId,
          e.dayOfWeek,
          e.mealSlot,
          e.recipeId,
          e.ingredientId,
          e.label,
          if (stated == null) null else jsonEncode(stated.toJson()),
          e.quantity,
          e.unit?.id,
          e.measureId,
          jsonEncode(e.eaterIds),
          e.portions,
          feastCopy,
          i,
          now,
        ];
        if (feastCopy == null) {
          // Copies the whole row whatever its kind, including a snack's
          // amount and a meal out's words and figures.
          await _insertCopiedEntry(tx, _uuid.v4(), values);
          continue;
        }
        // A dish's id follows from the copy, as the feast's does, so two
        // phones copying at once write one row.
        final id = copiedFeastRowId(e.id, key);
        final standing = await tx.getOptional(
          'SELECT id FROM plan_entry WHERE id = ?',
          [id],
        );
        if (standing == null) {
          await _insertCopiedEntry(tx, id, values);
        } else {
          await tx.execute(
            'UPDATE plan_entry SET household_id = ?, week_plan_id = ?, '
            'day_of_week = ?, meal_slot = ?, recipe_id = ?, ingredient_id = ?, '
            'label = ?, macros = ?, quantity = ?, unit = ?, measure_id = ?, '
            'eaters = ?, portions = ?, feast_id = ?, sort_order = ?, '
            'updated_at = ?, deleted_at = NULL WHERE id = ?',
            [...values, id],
          );
        }
      }
      await copyOptionalTicksIn(
        tx,
        householdId: _householdId,
        meals: entries,
        sourceKey: isoDateOf(source.weekStart),
        targetKey: key,
        targetWeekId: weekId,
      );
    });
    return (
      meals: mealsIn(source.entries),
      variantsLeftBehind: await _variantsLeftBehind(source.id),
    );
  }

  /// `household_id, week_plan_id, day_of_week, meal_slot, recipe_id,
  /// ingredient_id, label, macros, quantity, unit, measure_id, eaters,
  /// portions, feast_id, sort_order` and the time, as [values] holds them.
  Future<void> _insertCopiedEntry(
    SqliteWriteContext tx,
    String id,
    List<Object?> values,
  ) => tx.execute(
    'INSERT INTO plan_entry (id, household_id, week_plan_id, day_of_week, '
    'meal_slot, recipe_id, ingredient_id, label, macros, quantity, unit, '
    'measure_id, eaters, portions, feast_id, sort_order, created_at, '
    'updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [id, ...values, values.last],
  );

  /// Copies the live feasts of the week [sourceWeekId] into [targetWeekId]:
  /// the name, slot, time to eat, eaters, guests, cooks and Scale to, and no
  /// plan, so each is planned again. Returns each source feast's copy by its
  /// id, or null for one whose copy already stands, which is left alone.
  ///
  /// A copy's id follows from its source and the target week, so two phones
  /// copying at once write one feast. A copy deleted since is brought back
  /// with the source's values and its old plan set aside.
  Future<Map<String, String?>> _copyFeastsIn(
    SqliteWriteContext tx, {
    required String sourceWeekId,
    required String targetKey,
    required String targetWeekId,
    required String now,
  }) async {
    final rows = await tx.getAll(
      'SELECT id, day_of_week, meal_slot, name, eat_at, eaters, guests, '
      // A count from 1 to 4, as the server holds it.
      'MIN(4, MAX(1, IFNULL(cooks, 1))) AS cooks, '
      'scale_to_recipe_id FROM feast '
      'WHERE week_plan_id = ? AND deleted_at IS NULL',
      [sourceWeekId],
    );
    final copies = <String, String?>{};
    for (final r in rows) {
      final source = r['id'] as String;
      final id = copiedFeastRowId(source, targetKey);
      final values = [
        _householdId,
        targetWeekId,
        r['day_of_week'],
        r['meal_slot'],
        r['name'],
        r['eat_at'],
        r['eaters'],
        r['guests'],
        r['cooks'],
        r['scale_to_recipe_id'],
        now,
      ];
      final standing = await tx.getOptional(
        'SELECT deleted_at FROM feast WHERE id = ?',
        [id],
      );
      if (standing == null) {
        await tx.execute(
          'INSERT INTO feast (id, household_id, week_plan_id, day_of_week, '
          'meal_slot, name, eat_at, eaters, guests, cooks, scale_to_recipe_id, '
          'updated_at, created_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [id, ...values, now],
        );
      } else if (standing['deleted_at'] != null) {
        await tx.execute(
          'UPDATE feast SET household_id = ?, week_plan_id = ?, '
          'day_of_week = ?, meal_slot = ?, name = ?, eat_at = ?, eaters = ?, '
          'guests = ?, cooks = ?, scale_to_recipe_id = ?, updated_at = ?, '
          'deleted_at = NULL WHERE id = ?',
          [...values, id],
        );
        await tx.execute(
          'UPDATE feast_plan SET deleted_at = ?, updated_at = ? '
          'WHERE feast_id = ? AND deleted_at IS NULL',
          [now, now, id],
        );
      } else {
        copies[source] = null;
        continue;
      }
      copies[source] = id;
    }
    return copies;
  }

  @override
  Future<void> applyPlanChanges(
    List<PlanChange> changes,
  ) => _db.writeTransaction((tx) async {
    final now = _now();
    for (final change in changes) {
      final row = await _currentRow(tx, change.expected);
      switch (change) {
        case PlanAdd(:final target):
          final label = target is PlanOutTarget ? target.label.trim() : null;
          if (label != null && label.isEmpty) {
            throw ArgumentError('a meal out needs words');
          }
          await _insertIn(
            tx,
            id: _uuid.v4(),
            weekKey: _weekKey(change.weekStart),
            dayOfWeek: change.dayOfWeek,
            mealSlot: change.mealSlot,
            eaters: jsonEncode(change.eaterIds),
            recipeId: target is PlanRecipeTarget ? target.recipeId : null,
            ingredientId: target is PlanIngredientTarget
                ? target.ingredientId
                : null,
            label: label,
            quantity: target is PlanIngredientTarget ? target.quantity : null,
            unit: target is PlanIngredientTarget ? target.unit?.id : null,
            measureId: target is PlanIngredientTarget ? target.measureId : null,
          );
        case PlanRemove(:final expected):
          await _softDelete(tx, expected.id, now);
        case PlanMove(:final expected):
          await _softDelete(tx, expected.id, now);
          // The same meal, whole, at its new place.
          await _insertIn(
            tx,
            id: _uuid.v4(),
            weekKey: _weekKey(change.weekStart),
            dayOfWeek: change.dayOfWeek,
            mealSlot: change.mealSlot,
            eaters: row!['eaters'] as String? ?? '[]',
            recipeId: row['recipe_id'] as String?,
            ingredientId: row['ingredient_id'] as String?,
            label: row['label'] as String?,
            macros: row['macros'] as String?,
            quantity: (row['quantity'] as num?)?.toDouble(),
            unit: row['unit'] as String?,
            measureId: row['measure_id'] as String?,
            portions: row['portions'] as int?,
            // Still in the cooking it was in: a move never makes a meal from
            // a pot one to cook and buy for again.
            cooking: row['cooking'] as String?,
          );
        case PlanSetEaters(:final expected, :final eaterIds):
          await tx.execute(
            'UPDATE plan_entry SET eaters = ?, updated_at = ? WHERE id = ?',
            [jsonEncode(eaterIds), now, expected.id],
          );
        case PlanHadInstead(:final expected, :final memberId, :final meal):
          await _setInsteadIn(tx, expected.id, memberId, meal, now);
        case PlanMakeBatch(:final recipeId, :final madeOn, :final batches):
          await insertMadeBatch(
            tx,
            householdId: _householdId,
            recipeId: recipeId,
            batches: batches,
            madeOn: madeOn,
          );
        case PlanFinishBatch(:final batch):
          if (!await finishMadeBatch(tx, batch.id)) {
            throw PlanChangedError(batch.id);
          }
      }
    }
  });

  /// The live row behind [expected], refused with [PlanChangedError] when it
  /// is gone or no longer the meal the change was drawn from. Null for an add.
  Future<Row?> _currentRow(SqliteWriteContext tx, PlanEntry? expected) async {
    if (expected == null) return null;
    final row = await tx.getOptional(
      'SELECT day_of_week, meal_slot, recipe_id, ingredient_id, label, '
      'macros, quantity, unit, measure_id, eaters, portions, cooking '
      'FROM plan_entry WHERE id = ? AND deleted_at IS NULL',
      [expected.id],
    );
    final eaters = row == null
        ? null
        : (jsonDecode(row['eaters'] as String? ?? '[]') as List).cast<String>();
    final same =
        row != null &&
        row['day_of_week'] == expected.dayOfWeek &&
        row['meal_slot'] == expected.mealSlot &&
        row['recipe_id'] == expected.recipeId &&
        row['ingredient_id'] == expected.ingredientId &&
        row['label'] == expected.label &&
        row['portions'] == expected.portions &&
        _sameIds(eaters!, expected.eaterIds);
    if (!same) throw PlanChangedError(expected.id);
    return row;
  }

  static bool _sameIds(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  Future<void> _softDelete(SqliteWriteContext tx, String entryId, String now) =>
      tx.execute(
        'UPDATE plan_entry SET deleted_at = ?, updated_at = ? WHERE id = ?',
        [now, now, entryId],
      );

  @override
  Future<LastAmount?> lastIngredientAmount(String ingredientId) async {
    final row = await _db.getOptional(
      'SELECT quantity, unit, measure_id FROM plan_entry '
      'WHERE ingredient_id = ? AND deleted_at IS NULL AND quantity IS NOT NULL '
      'ORDER BY created_at DESC LIMIT 1',
      [ingredientId],
    );
    return row == null ? null : _lastAmountOf(row);
  }

  /// One row per recipe the source week edited, named and counted. An optional
  /// tick is no edit and is copied; nothing is written for the rest.
  Future<List<VariantLeftBehind>> _variantsLeftBehind(String weekPlanId) async {
    final rows = await _db.getAll(
      'SELECT r.title, COUNT(*) AS n '
      'FROM week_recipe_line_override wro '
      'JOIN recipe r ON r.id = wro.recipe_id AND r.deleted_at IS NULL '
      'WHERE wro.week_plan_id = ? AND wro.deleted_at IS NULL '
      "AND wro.action <> 'include' "
      'GROUP BY r.id, r.title ORDER BY r.title',
      [weekPlanId],
    );
    return [
      for (final r in rows)
        (recipeTitle: r['title'] as String, changes: r['n'] as int),
    ];
  }

  String _now() => DateTime.now().toUtc().toIso8601String();
}

/// The id of the `week_plan` row for [weekKey], created on first use.
Future<String> getOrCreateWeekPlan(
  SqliteWriteContext tx, {
  required String weekKey,
  required String householdId,
}) async {
  final existing = await tx.getOptional(
    'SELECT id FROM week_plan WHERE week_start_date = ? AND deleted_at IS NULL',
    [weekKey],
  );
  if (existing != null) return existing['id'] as String;
  final id = _uuid.v4();
  final now = DateTime.now().toUtc().toIso8601String();
  await tx.execute(
    'INSERT INTO week_plan (id, household_id, week_start_date, created_at, '
    'updated_at) VALUES (?, ?, ?, ?, ?)',
    [id, householdId, weekKey, now, now],
  );
  return id;
}

/// The household's live members in display order. Shared with the cook-plan
/// and shopping repositories. A row without a factor reads `1`, never zero.
Future<List<Member>> loadMembers(SqliteReadContext db) async => _membersFrom(
  await db.getAll(
    'SELECT id, display_name, portion_factor, here '
    'FROM household_member '
    'WHERE deleted_at IS NULL '
    'ORDER BY sort_order, display_name',
  ),
);

List<Member> _membersFrom(List<Row> rows) => [
  for (final r in rows)
    Member(
      id: r['id'] as String,
      displayName: r['display_name'] as String,
      portionFactor: (r['portion_factor'] as num?)?.toDouble() ?? 1,
      // A row synced before 0062 has no value: everyone was here.
      isHere: (r['here'] as int?) != 0,
    ),
];

/// A stored amount row (`quantity`, `unit`, `measure_id`) as a [LastAmount].
/// An unknown unit id reads as none, and the amount is then passed over.
LastAmount? _lastAmountOf(Row row) {
  final quantity = (row['quantity'] as num?)?.toDouble();
  if (quantity == null) return null;
  final unitId = row['unit'] as String?;
  return (
    quantity: quantity,
    unit: unitId == null ? null : unitById(unitId),
    measureId: row['measure_id'] as String?,
  );
}
