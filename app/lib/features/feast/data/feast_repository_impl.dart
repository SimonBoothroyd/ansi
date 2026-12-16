/// [FeastRepository] and [HomeKitchenRepository] over the local PowerSync
/// SQLite.
///
/// A feast is a home's row with its dishes as ordinary `plan_entry` meals
/// naming it, written in one transaction, the feast first so the upload
/// meets its foreign key in order. A feast's plan lives in one `feast_plan`
/// row whose id follows from the feast, so two phones planning at once
/// write the same row and the last plan up stays. Local tables are views:
/// a write is a SELECT then an INSERT or UPDATE, never an UPSERT. Deletes
/// are soft, and an undo restores exactly the rows its delete stamped.
library;

import 'dart:convert';

import 'package:sqlite3/common.dart' show Row;
import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../../../core/week_shape.dart';
import '../../planning/data/planning_repository_impl.dart'
    show getOrCreateWeekPlan;
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';
import '../domain/feast_repository.dart';
import '../domain/home_kitchen.dart';

const _uuid = Uuid();

/// The `feast_plan` row of [feastId], on every phone.
String feastPlanRowId(String feastId) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_plan:$feastId');

/// The `feast_tick` row of [taskId] in [feastId]'s plan, on every phone.
String feastTickRowId(String feastId, String taskId) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_tick:$feastId:$taskId');

class SqliteFeastRepository implements FeastRepository {
  const SqliteFeastRepository(
    this._db, {
    required String householdId,
    DateTime Function() clock = DateTime.now,
  }) : _householdId = householdId,
       _clock = clock;

  final SqliteConnection _db;

  /// The home stamped on the rows this writes.
  final String _householdId;
  final DateTime Function() _clock;

  String _now() => _clock().toUtc().toIso8601String();

  @override
  Stream<List<Feast>> watchWeekFeasts(DateTime weekStart) {
    final key = isoDateOf(weekStart);
    // Every table the read joins contributes a column, so a change to any
    // of them re-fires the watch (SQLite drops an unused LEFT JOIN).
    return _db
        .watch(
          'SELECT wp.id, f.id, pe.id, r.title FROM week_plan wp '
          'LEFT JOIN feast f ON f.week_plan_id = wp.id '
          'LEFT JOIN plan_entry pe ON pe.feast_id = f.id '
          'LEFT JOIN recipe r ON r.id = pe.recipe_id '
          'WHERE wp.week_start_date = ? AND wp.deleted_at IS NULL',
          parameters: [key],
        )
        .asyncMap((_) => _feastsWhere('wp.week_start_date = ?', [key]));
  }

  @override
  Stream<Feast?> watchFeast(String feastId) => _db
      .watch(
        'SELECT f.id, wp.id, pe.id, r.title FROM feast f '
        'LEFT JOIN week_plan wp ON wp.id = f.week_plan_id '
        'LEFT JOIN plan_entry pe ON pe.feast_id = f.id '
        'LEFT JOIN recipe r ON r.id = pe.recipe_id '
        'WHERE f.id = ?',
        parameters: [feastId],
      )
      .asyncMap((_) => loadFeast(feastId));

  @override
  Future<Feast?> loadFeast(String feastId) async =>
      (await _feastsWhere('f.id = ?', [feastId])).firstOrNull;

  Future<List<Feast>> _feastsWhere(String where, List<Object?> args) async {
    final rows = await _db.getAll(
      'SELECT f.*, wp.week_start_date FROM feast f '
      'JOIN week_plan wp ON wp.id = f.week_plan_id '
      'WHERE $where AND f.deleted_at IS NULL '
      'ORDER BY f.day_of_week, f.created_at, f.id',
      args,
    );
    if (rows.isEmpty) return const [];
    final ids = [for (final r in rows) r['id'] as String];
    final dishRows = await _db.getAll(
      'SELECT pe.id, pe.feast_id, pe.recipe_id, r.title, r.servings_base '
      'FROM plan_entry pe '
      'LEFT JOIN recipe r ON r.id = pe.recipe_id AND r.deleted_at IS NULL '
      'WHERE pe.feast_id IN (${List.filled(ids.length, '?').join(', ')}) '
      'AND pe.deleted_at IS NULL AND pe.recipe_id IS NOT NULL '
      'ORDER BY pe.sort_order, pe.created_at, pe.id',
      ids,
    );
    final dishes = <String, List<FeastMeal>>{};
    for (final d in dishRows) {
      (dishes[d['feast_id'] as String] ??= []).add(
        FeastMeal(
          entryId: d['id'] as String,
          recipeId: d['recipe_id'] as String,
          title: d['title'] as String?,
          servingsBase: (d['servings_base'] as num?)?.toDouble(),
        ),
      );
    }
    return [for (final r in rows) _feastFrom(r, dishes[r['id']] ?? const [])];
  }

  Feast _feastFrom(Row r, List<FeastMeal> dishes) {
    int eatAt;
    try {
      eatAt = parseClock(r['eat_at'] as String? ?? '');
    } on FormatException {
      eatAt = kFeastDefaultEatAt;
    }
    return Feast(
      id: r['id'] as String,
      weekStart: DateTime.parse('${r['week_start_date']}T00:00:00Z'),
      dayOfWeek: r['day_of_week'] as int,
      mealSlot: r['meal_slot'] as String,
      name: r['name'] as String,
      eatAt: eatAt,
      eaterIds: _strings(r['eaters']),
      guests: (r['guests'] as int?) ?? 0,
      cooks: feastCooksFromRow(r['cooks']),
      dishes: dishes,
      scaleToRecipeId: r['scale_to_recipe_id'] as String?,
    );
  }

  @override
  Future<String> createFeast({
    required DateTime weekStart,
    required int dayOfWeek,
    required FeastDraft draft,
  }) async {
    final id = _uuid.v4();
    final now = _now();
    await _db.writeTransaction((tx) async {
      final weekId = await getOrCreateWeekPlan(
        tx,
        weekKey: isoDateOf(weekStart),
        householdId: _householdId,
      );
      await tx.execute(
        'INSERT INTO feast (id, household_id, week_plan_id, day_of_week, '
        'meal_slot, name, eat_at, eaters, guests, cooks, scale_to_recipe_id, '
        'created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          id,
          _householdId,
          weekId,
          dayOfWeek,
          ..._feastColumns(draft),
          now,
          now,
        ],
      );
      for (final dish in draft.dishes) {
        await _insertDish(
          tx,
          feastId: id,
          weekId: weekId,
          dayOfWeek: dayOfWeek,
          recipeId: dish.recipeId,
          draft: draft,
          now: now,
        );
      }
    });
    return id;
  }

  /// `meal_slot, name, eat_at, eaters, guests, cooks, scale_to_recipe_id`.
  List<Object?> _feastColumns(FeastDraft draft) => [
    draft.mealSlot.trim(),
    draft.name.trim(),
    formatClock(draft.eatAt),
    jsonEncode(draft.eaterIds),
    draft.guests,
    feastCooksClamped(draft.cooks),
    draft.scaleToDish?.recipeId,
  ];

  Future<void> _insertDish(
    SqliteWriteContext tx, {
    required String feastId,
    required String weekId,
    required int dayOfWeek,
    required String recipeId,
    required FeastDraft draft,
    required String now,
  }) async {
    final order = await tx.get(
      'SELECT COALESCE(MAX(sort_order), -1) AS m FROM plan_entry '
      'WHERE week_plan_id = ? AND day_of_week = ?',
      [weekId, dayOfWeek],
    );
    await tx.execute(
      'INSERT INTO plan_entry (id, household_id, week_plan_id, day_of_week, '
      'meal_slot, recipe_id, eaters, portions, feast_id, sort_order, '
      'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _uuid.v4(),
        _householdId,
        weekId,
        dayOfWeek,
        draft.mealSlot.trim(),
        recipeId,
        jsonEncode(draft.eaterIds),
        draft.servings,
        feastId,
        (order['m'] as int) + 1,
        now,
        now,
      ],
    );
  }

  @override
  Future<void> updateFeast(String feastId, FeastDraft draft) async {
    final now = _now();
    await _db.writeTransaction((tx) async {
      final feast = await tx.getOptional(
        'SELECT week_plan_id, day_of_week FROM feast WHERE id = ?',
        [feastId],
      );
      if (feast == null) throw StateError('that feast is gone');
      await tx.execute(
        'UPDATE feast SET meal_slot = ?, name = ?, eat_at = ?, eaters = ?, '
        'guests = ?, cooks = ?, scale_to_recipe_id = ?, updated_at = ? '
        'WHERE id = ?',
        [..._feastColumns(draft), now, feastId],
      );
      final live = await tx.getAll(
        'SELECT id, recipe_id FROM plan_entry '
        'WHERE feast_id = ? AND deleted_at IS NULL',
        [feastId],
      );
      final wanted = [for (final d in draft.dishes) d.recipeId];
      // A dish on twice is two meals: each wanted recipe takes one live row.
      final unclaimed = [...live];
      for (final recipeId in wanted) {
        final i = unclaimed.indexWhere((r) => r['recipe_id'] == recipeId);
        if (i >= 0) {
          await tx.execute(
            'UPDATE plan_entry SET meal_slot = ?, eaters = ?, portions = ?, '
            'updated_at = ? WHERE id = ?',
            [
              draft.mealSlot.trim(),
              jsonEncode(draft.eaterIds),
              draft.servings,
              now,
              unclaimed.removeAt(i)['id'],
            ],
          );
        } else {
          await _insertDish(
            tx,
            feastId: feastId,
            weekId: feast['week_plan_id'] as String,
            dayOfWeek: feast['day_of_week'] as int,
            recipeId: recipeId,
            draft: draft,
            now: now,
          );
        }
      }
      for (final gone in unclaimed) {
        await tx.execute(
          'UPDATE plan_entry SET deleted_at = ?, updated_at = ? WHERE id = ?',
          [now, now, gone['id']],
        );
      }
    });
  }

  @override
  Future<RemovedFeast> removeFeast(String feastId) async {
    final now = _now();
    await _db.writeTransaction((tx) async {
      await tx.execute(
        'UPDATE feast SET deleted_at = ?, updated_at = ? WHERE id = ?',
        [now, now, feastId],
      );
      await tx.execute(
        'UPDATE plan_entry SET deleted_at = ?, updated_at = ? '
        'WHERE feast_id = ? AND deleted_at IS NULL',
        [now, now, feastId],
      );
    });
    return (feastId: feastId, deletedAt: now);
  }

  @override
  Future<void> restoreFeast(RemovedFeast removed) async {
    final now = _now();
    await _db.writeTransaction((tx) async {
      await tx.execute(
        'UPDATE feast SET deleted_at = NULL, updated_at = ? WHERE id = ?',
        [now, removed.feastId],
      );
      await tx.execute(
        'UPDATE plan_entry SET deleted_at = NULL, updated_at = ? '
        'WHERE feast_id = ? AND deleted_at = ?',
        [now, removed.feastId, removed.deletedAt],
      );
    });
  }

  @override
  Stream<FeastPlanRecord?> watchPlan(String feastId) => _db
      .watch(
        'SELECT id, updated_at FROM feast_plan WHERE id = ?',
        parameters: [feastPlanRowId(feastId)],
      )
      .asyncMap((_) => loadPlan(feastId));

  @override
  Future<FeastPlanRecord?> loadPlan(String feastId) async {
    final r = await _db.getOptional(
      'SELECT * FROM feast_plan WHERE id = ? AND deleted_at IS NULL',
      [feastPlanRowId(feastId)],
    );
    if (r == null) return null;
    final member = r['planning_member_id'] as String?;
    final device = r['planning_device'] as String?;
    final started = DateTime.tryParse(
      r['planning_started_at'] as String? ?? '',
    );
    return FeastPlanRecord(
      feastId: feastId,
      plan: _object(r['plan']),
      setup: _object(r['setup']),
      fingerprint: r['fingerprint'] as String?,
      clashes: r['clashes'] == null
          ? null
          : [
              for (final c in _list(r['clashes']))
                if (c is Map) Map<String, Object?>.from(c),
            ],
      spentUsd: (r['spent_usd'] as num?)?.toDouble(),
      plannedAt: DateTime.tryParse(r['planned_at'] as String? ?? '')?.toLocal(),
      underWay: member == null || started == null
          ? null
          : (
              memberId: member,
              device: device ?? '',
              startedAt: started.toLocal(),
            ),
    );
  }

  @override
  Future<void> savePlan(
    String feastId, {
    required Map<String, Object?> plan,
    required Map<String, Object?> setup,
    required String fingerprint,
    required double spentUsd,
    List<Map<String, Object?>>? clashes,
    String? plannedBy,
  }) => _writePlanRow(
    feastId,
    'plan = ?, setup = ?, fingerprint = ?, clashes = ?, spent_usd = ?, '
    'planned_at = ?, planned_by = ?, planning_member_id = NULL, '
    'planning_device = NULL, planning_started_at = NULL',
    [
      jsonEncode(plan),
      jsonEncode(setup),
      fingerprint,
      if (clashes == null) null else jsonEncode(clashes),
      spentUsd,
      _now(),
      plannedBy,
    ],
  );

  @override
  Future<void> markUnderWay(
    String feastId, {
    required String memberId,
    required String device,
  }) => _writePlanRow(
    feastId,
    'planning_member_id = ?, planning_device = ?, planning_started_at = ?',
    [memberId, device, _now()],
  );

  @override
  Future<void> clearUnderWay(String feastId) => _writePlanRow(
    feastId,
    'planning_member_id = NULL, planning_device = NULL, '
    'planning_started_at = NULL',
    const [],
  );

  @override
  Stream<FeastLive> watchLive(String feastId) => _db
      .watch(
        // One column from each table the read takes, so a tick, a nudge or a
        // new plan re-fires it.
        'SELECT t.id FROM feast_tick t WHERE t.feast_id = ? '
        'UNION ALL SELECT n.id FROM feast_nudge n WHERE n.feast_id = ? '
        'UNION ALL SELECT e.id FROM feast_extension e WHERE e.feast_id = ? '
        'UNION ALL SELECT p.updated_at FROM feast_plan p WHERE p.id = ?',
        parameters: [feastId, feastId, feastId, feastPlanRowId(feastId)],
      )
      .asyncMap((_) => _loadLive(feastId));

  Future<FeastLive> _loadLive(String feastId) async {
    final plan = await _db.getOptional(
      'SELECT planned_at FROM feast_plan WHERE id = ? AND deleted_at IS NULL',
      [feastPlanRowId(feastId)],
    );
    final plannedAt = _instant(plan?['planned_at']);
    if (plannedAt == null) return FeastLive.none;
    bool onThisPlan(Row r) =>
        _instant(r['plan_planned_at'])?.isAtSameMomentAs(plannedAt) ?? false;
    final ticks = await _db.getAll(
      'SELECT task_id, plan_planned_at, ticked_at FROM feast_tick '
      'WHERE feast_id = ? AND deleted_at IS NULL',
      [feastId],
    );
    final nudges = await _db.getAll(
      'SELECT id, plan_planned_at, minutes, kept, nudged_at FROM feast_nudge '
      'WHERE feast_id = ? AND deleted_at IS NULL',
      [feastId],
    );
    final extensions = await _db.getAll(
      'SELECT task_id, plan_planned_at, minutes FROM feast_extension '
      'WHERE feast_id = ? AND deleted_at IS NULL',
      [feastId],
    );
    final extended = <String, int>{};
    for (final r in extensions) {
      if (!onThisPlan(r)) continue;
      final task = r['task_id'] as String;
      extended[task] = (extended[task] ?? 0) + ((r['minutes'] as int?) ?? 0);
    }
    return FeastLive(
      extended: extended,
      ticks: {
        for (final r in ticks)
          if (onThisPlan(r))
            if (_instant(r['ticked_at']) case final at?)
              r['task_id'] as String: at,
      },
      nudges:
          [
            for (final r in nudges)
              if (onThisPlan(r))
                if (_instant(r['nudged_at']) case final at?)
                  FeastNudge(
                    id: r['id'] as String,
                    minutes: (r['minutes'] as int?) ?? 0,
                    kept: _strings(r['kept']).toSet(),
                    at: at,
                  ),
          ]..sort((a, b) {
            final byAt = a.at.compareTo(b.at);
            return byAt != 0 ? byAt : a.id.compareTo(b.id);
          }),
    );
  }

  @override
  Future<void> setTick(
    String feastId,
    String taskId, {
    required bool done,
    required DateTime at,
  }) => _db.writeTransaction((tx) async {
    final id = feastTickRowId(feastId, taskId);
    final now = _now();
    final there = await tx.getOptional(
      'SELECT id FROM feast_tick WHERE id = ?',
      [id],
    );
    if (!done) {
      if (there != null) {
        await tx.execute(
          'UPDATE feast_tick SET deleted_at = ?, updated_at = ? WHERE id = ?',
          [now, now, id],
        );
      }
      return;
    }
    final plannedAt = await _plannedAt(tx, feastId);
    final tickedAt = at.toUtc().toIso8601String();
    if (there == null) {
      await tx.execute(
        'INSERT INTO feast_tick (id, household_id, feast_id, task_id, '
        'plan_planned_at, ticked_at, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [id, _householdId, feastId, taskId, plannedAt, tickedAt, now, now],
      );
    } else {
      await tx.execute(
        'UPDATE feast_tick SET plan_planned_at = ?, ticked_at = ?, '
        'deleted_at = NULL, updated_at = ? WHERE id = ?',
        [plannedAt, tickedAt, now, id],
      );
    }
  });

  @override
  Future<void> nudge(
    String feastId, {
    required int minutes,
    required Set<String> kept,
    required DateTime at,
  }) => _db.writeTransaction((tx) async {
    final now = _now();
    await tx.execute(
      'INSERT INTO feast_nudge (id, household_id, feast_id, plan_planned_at, '
      'minutes, kept, nudged_at, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _uuid.v4(),
        _householdId,
        feastId,
        await _plannedAt(tx, feastId),
        minutes,
        jsonEncode(kept.toList()..sort()),
        at.toUtc().toIso8601String(),
        now,
        now,
      ],
    );
  });

  @override
  Future<void> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
  }) => _db.writeTransaction((tx) async {
    final now = _now();
    await tx.execute(
      'INSERT INTO feast_extension (id, household_id, feast_id, task_id, '
      'plan_planned_at, minutes, extended_at, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _uuid.v4(),
        _householdId,
        feastId,
        taskId,
        await _plannedAt(tx, feastId),
        minutes.clamp(-240, 240),
        at.toUtc().toIso8601String(),
        now,
        now,
      ],
    );
  });

  /// The current plan's `planned_at`, as stored: what a tick or a nudge
  /// names it by.
  Future<String> _plannedAt(SqliteReadContext tx, String feastId) async {
    final row = await tx.getOptional(
      'SELECT planned_at FROM feast_plan WHERE id = ? AND deleted_at IS NULL',
      [feastPlanRowId(feastId)],
    );
    final plannedAt = row?['planned_at'] as String?;
    if (plannedAt == null) throw StateError('that feast has no plan yet');
    return plannedAt;
  }

  /// Sets [assignments] on the feast's plan row, making the row first when
  /// this phone has none.
  Future<void> _writePlanRow(
    String feastId,
    String assignments,
    List<Object?> args,
  ) => _db.writeTransaction((tx) async {
    final id = feastPlanRowId(feastId);
    final now = _now();
    final there = await tx.getOptional(
      'SELECT id FROM feast_plan WHERE id = ?',
      [id],
    );
    if (there == null) {
      await tx.execute(
        'INSERT INTO feast_plan (id, household_id, feast_id, created_at, '
        'updated_at) VALUES (?, ?, ?, ?, ?)',
        [id, _householdId, feastId, now, now],
      );
    }
    await tx.execute(
      'UPDATE feast_plan SET $assignments, deleted_at = NULL, updated_at = ? '
      'WHERE id = ?',
      [...args, now, id],
    );
  });
}

class SqliteHomeKitchenRepository implements HomeKitchenRepository {
  const SqliteHomeKitchenRepository(
    this._db, {
    required String householdId,
    DateTime Function() clock = DateTime.now,
  }) : _householdId = householdId,
       _clock = clock;

  final SqliteConnection _db;
  final String _householdId;
  final DateTime Function() _clock;

  @override
  Stream<HomeKitchen?> watchKitchen() => _db
      .watch(
        'SELECT kitchen FROM household WHERE id = ? AND deleted_at IS NULL',
        parameters: [_householdId],
      )
      .map(
        (rows) => rows.isEmpty
            ? null
            : HomeKitchen.tryParse(_object(rows.first['kitchen'])),
      );

  @override
  Future<HomeKitchen?> loadKitchen() async {
    final row = await _db.getOptional(
      'SELECT kitchen FROM household WHERE id = ? AND deleted_at IS NULL',
      [_householdId],
    );
    return row == null ? null : HomeKitchen.tryParse(_object(row['kitchen']));
  }

  @override
  Future<void> setKitchen(HomeKitchen kitchen) => _db.execute(
    'UPDATE household SET kitchen = ?, updated_at = ? WHERE id = ?',
    [
      jsonEncode(kitchen.toJson()),
      _clock().toUtc().toIso8601String(),
      _householdId,
    ],
  );

  @override
  Stream<String?> watchHomeName() => _db
      .watch(
        'SELECT name FROM household WHERE id = ? AND deleted_at IS NULL',
        parameters: [_householdId],
      )
      .map((rows) => rows.isEmpty ? null : rows.first['name'] as String?);
}

Map<String, Object?>? _object(Object? text) {
  if (text is! String) return null;
  try {
    final decoded = jsonDecode(text);
    return decoded is Map ? Map<String, Object?>.from(decoded) : null;
  } on FormatException {
    return null;
  }
}

List<Object?> _list(Object? text) {
  if (text is! String) return const [];
  try {
    final decoded = jsonDecode(text);
    return decoded is List ? decoded.cast<Object?>() : const [];
  } on FormatException {
    return const [];
  }
}

/// A stored time as an instant, whichever way it was written: this phone's
/// ISO text or the server's.
DateTime? _instant(Object? text) =>
    text is String ? DateTime.tryParse(text) : null;

List<String> _strings(Object? text) => [
  for (final v in _list(text))
    if (v is String) v,
];
