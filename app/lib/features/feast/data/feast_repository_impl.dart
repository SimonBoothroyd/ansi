/// [FeastRepository] and [HomeKitchenRepository] over the local PowerSync
/// SQLite.
///
/// A feast is a home's row with its dishes as ordinary `plan_entry` meals
/// naming it. The form saves a feast through the server (`FeastSaver`), so
/// here it is read, taken off the Week and put back. A feast's plan lives
/// in one `feast_plan` row whose id follows from the feast, written by the
/// server (`feast-plan`) and only read here. Local tables are views:
/// a write is a SELECT then an INSERT or UPDATE, never an UPSERT. Deletes
/// are soft, and an undo restores exactly the rows its delete stamped.
library;

import 'dart:convert';

import 'package:sqlite3/common.dart' show Row;
import 'package:sqlite_async/sqlite_async.dart';
import 'package:uuid/uuid.dart';

import '../../../core/week_shape.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_repository.dart';
import '../domain/home_kitchen.dart';

const _uuid = Uuid();

/// The `feast_plan` row of [feastId], on every phone.
String feastPlanRowId(String feastId) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_plan:$feastId');

/// The `feast_start` row of [taskId] in [feastId]'s plan, on every phone.
String feastStartRowId(String feastId, String taskId) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_start:$feastId:$taskId');

/// The `feast_nudge` row of what one tap ([FeastTap.slipKey]) or one press of
/// *+5 min* cost the plan, so two phones making one tap move it once.
String feastSlipRowId(String feastId, String slipKey) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_slip:$feastId:$slipKey');

String _extensionSlipId(String extensionId) =>
    _uuid.v5(Namespace.url.value, 'ansi:feast_slip:extension:$extensionId');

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
    );
  }

  @override
  Stream<FeastLive> watchLive(String feastId) => _db
      .watch(
        // One column from each table the read takes, so anything the
        // kitchen does, or a new plan, re-fires it.
        'SELECT t.id FROM feast_tick t WHERE t.feast_id = ? '
        'UNION ALL SELECT n.id FROM feast_nudge n WHERE n.feast_id = ? '
        'UNION ALL SELECT e.id FROM feast_extension e WHERE e.feast_id = ? '
        'UNION ALL SELECT s.id FROM feast_start s WHERE s.feast_id = ? '
        'UNION ALL SELECT d.id FROM feast_edit d WHERE d.feast_id = ? '
        'UNION ALL SELECT p.updated_at FROM feast_plan p WHERE p.id = ?',
        parameters: [
          for (var i = 0; i < 5; i++) feastId,
          feastPlanRowId(feastId),
        ],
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
    final starts = await _db.getAll(
      'SELECT task_id, plan_planned_at, started_at FROM feast_start '
      'WHERE feast_id = ? AND deleted_at IS NULL',
      [feastId],
    );
    final edits = await _db.getAll(
      'SELECT id, plan_planned_at, changes, serve_at, edited_at '
      'FROM feast_edit WHERE feast_id = ? AND deleted_at IS NULL',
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
      starts: {
        for (final r in starts)
          if (onThisPlan(r))
            if (_instant(r['started_at']) case final at?)
              r['task_id'] as String: at,
      },
      edits:
          [
            for (final r in edits)
              if (onThisPlan(r))
                if (_instant(r['edited_at']) case final at?)
                  FeastEdit(
                    id: r['id'] as String,
                    at: at,
                    changes: feastChangesFrom(r['changes']),
                    serveAt: r['serve_at'] as int?,
                  ),
          ]..sort((a, b) {
            final byAt = a.at.compareTo(b.at);
            return byAt != 0 ? byAt : a.id.compareTo(b.id);
          }),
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
  Future<void> tap(String feastId, FeastTap tap, {required DateTime at}) =>
      _db.writeTransaction((tx) async {
        final plannedAt = await _plannedAt(tx, feastId);
        final when = at.toUtc().toIso8601String();
        for (final id in tap.finishes) {
          await _put(tx, 'feast_tick', feastTickRowId(feastId, id), {
            'feast_id': feastId,
            'task_id': id,
            'plan_planned_at': plannedAt,
            'ticked_at': when,
          });
        }
        for (final id in tap.starts) {
          await _put(tx, 'feast_start', feastStartRowId(feastId, id), {
            'feast_id': feastId,
            'task_id': id,
            'plan_planned_at': plannedAt,
            'started_at': when,
          });
        }
        await _slip(
          tx,
          feastSlipRowId(feastId, tap.slipKey),
          feastId,
          tap,
          plannedAt: plannedAt,
          when: when,
        );
      });

  @override
  Future<void> untap(String feastId, FeastTap tap) =>
      _db.writeTransaction((tx) async {
        for (final id in tap.finishes) {
          await _drop(tx, 'feast_tick', feastTickRowId(feastId, id));
        }
        for (final id in tap.starts) {
          await _drop(tx, 'feast_start', feastStartRowId(feastId, id));
        }
        // Whichever of the tap's tasks it was made on named the slip.
        for (final key in {
          tap.slipKey,
          for (final id in tap.starts) 'start:$id',
          for (final id in tap.finishes) 'finish:$id',
        }) {
          await _drop(tx, 'feast_nudge', feastSlipRowId(feastId, key));
        }
      });

  @override
  Future<String> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
    FeastTap? move,
  }) => _db.writeTransaction((tx) async {
    final id = _uuid.v4();
    final plannedAt = await _plannedAt(tx, feastId);
    final when = at.toUtc().toIso8601String();
    await _put(tx, 'feast_extension', id, {
      'feast_id': feastId,
      'task_id': taskId,
      'plan_planned_at': plannedAt,
      'minutes': minutes.clamp(-240, 240),
      'extended_at': when,
    });
    if (move != null) {
      await _slip(
        tx,
        _extensionSlipId(id),
        feastId,
        move,
        plannedAt: plannedAt,
        when: when,
      );
    }
    return id;
  });

  @override
  Future<void> undoExtend(String id) => _db.writeTransaction((tx) async {
    await _drop(tx, 'feast_extension', id);
    await _drop(tx, 'feast_nudge', _extensionSlipId(id));
  });

  @override
  Future<String> edit(
    String feastId, {
    required Map<String, FeastTask?> changes,
    required DateTime at,
    int? serveAt,
  }) => _db.writeTransaction((tx) async {
    final id = _uuid.v4();
    await _put(tx, 'feast_edit', id, {
      'feast_id': feastId,
      'plan_planned_at': await _plannedAt(tx, feastId),
      'changes': jsonEncode([
        for (final MapEntry(:key, :value) in changes.entries)
          {'id': key, 'task': value?.toJson()},
      ]),
      'serve_at': serveAt,
      'edited_at': at.toUtc().toIso8601String(),
    });
    return id;
  });

  @override
  Future<void> undoEdit(String id) =>
      _db.writeTransaction((tx) => _drop(tx, 'feast_edit', id));

  /// Moves what has not started by what [tap] cost, if anything.
  Future<void> _slip(
    SqliteWriteContext tx,
    String id,
    String feastId,
    FeastTap tap, {
    required String plannedAt,
    required String when,
  }) async {
    // A tap made again (undone, then done) costs what it costs now.
    if (tap.slip == 0) return _drop(tx, 'feast_nudge', id);
    await _put(tx, 'feast_nudge', id, {
      'feast_id': feastId,
      'plan_planned_at': plannedAt,
      'minutes': tap.slip.clamp(-240, 240),
      'kept': jsonEncode(tap.kept.toList()..sort()),
      'nudged_at': when,
    });
  }

  /// Writes the row [id] of [table], there or not (a synced table is a view,
  /// which takes no UPSERT), bringing back one that was taken out.
  Future<void> _put(
    SqliteWriteContext tx,
    String table,
    String id,
    Map<String, Object?> values,
  ) async {
    final now = _now();
    final there = await tx.getOptional('SELECT id FROM $table WHERE id = ?', [
      id,
    ]);
    if (there == null) {
      final row = {
        'id': id,
        'household_id': _householdId,
        ...values,
        'created_at': now,
        'updated_at': now,
      };
      await tx.execute(
        'INSERT INTO $table (${row.keys.join(', ')}) '
        'VALUES (${row.keys.map((_) => '?').join(', ')})',
        row.values.toList(),
      );
      return;
    }
    await tx.execute(
      'UPDATE $table SET ${values.keys.map((k) => '$k = ?').join(', ')}, '
      'deleted_at = NULL, updated_at = ? WHERE id = ?',
      [...values.values, now, id],
    );
  }

  Future<void> _drop(SqliteWriteContext tx, String table, String id) async {
    final now = _now();
    await tx.execute(
      'UPDATE $table SET deleted_at = ?, updated_at = ? '
      'WHERE id = ? AND deleted_at IS NULL',
      [now, now, id],
    );
  }

  /// The current plan's `planned_at`, as stored: what everything
  /// done to it names it by.
  Future<String> _plannedAt(SqliteReadContext tx, String feastId) async {
    final row = await tx.getOptional(
      'SELECT planned_at FROM feast_plan WHERE id = ? AND deleted_at IS NULL',
      [feastPlanRowId(feastId)],
    );
    final plannedAt = row?['planned_at'] as String?;
    if (plannedAt == null) throw StateError('that feast has no plan yet');
    return plannedAt;
  }
}

/// The tasks an edit's `changes` holds. One this build cannot read is left
/// as the plan has it, rather than taking the page down.
Map<String, FeastTask?> feastChangesFrom(Object? stored) {
  var json = stored;
  if (stored is String) {
    try {
      json = jsonDecode(stored);
    } on FormatException {
      return const {};
    }
  }
  if (json is! List) return const {};
  final out = <String, FeastTask?>{};
  for (final c in json) {
    if (c is! Map || c['id'] is! String) continue;
    final id = c['id'] as String;
    if (c['task'] == null) {
      out[id] = null;
      continue;
    }
    try {
      out[id] = FeastTask.fromJson(c['task'], 'changes.$id');
    } on FormatException {
      continue;
    }
  }
  return out;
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
