/// [FeastSaver] over the server's `feast_save`. It first waits for this
/// device's own queued writes to go up (a recipe made a moment ago must be
/// on the server before a feast can name it), then saves, then waits a
/// moment for the rows to come down, so the Week and planning read the
/// saved feast.
library;

import 'dart:async';

import 'package:sqlite_async/sqlite_async.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/week_shape.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_run.dart' show FeastUnreachable;
import '../domain/feast_saver.dart';
import 'feast_run_repository_impl.dart' show FeastRpc, feastCallDeadline;

/// How long a saved feast may take to come down before the form closes
/// anyway; sync brings it a moment later.
const feastSaveLands = Duration(seconds: 10);

/// How long a save waits for this device's queued writes to go up before
/// it is sent anyway; the server's answer covers whatever is still missing.
const feastSaveUploads = Duration(seconds: 10);

/// Waits, up to the given time, for this device's queued writes to upload.
typedef FeastUploadWait = Future<FeastUploads> Function(Duration within);

class RemoteFeastSaver implements FeastSaver {
  RemoteFeastSaver({
    required FeastRpc rpc,
    required SqliteConnection db,
    required String householdId,
    required FeastUploadWait uploads,
    Duration lands = feastSaveLands,
  }) : _rpc = rpc,
       _db = db,
       _householdId = householdId,
       _uploads = uploads,
       _lands = lands;

  factory RemoteFeastSaver.supabase(
    SupabaseClient client, {
    required SqliteConnection db,
    required String householdId,
    required FeastUploadWait uploads,
  }) => RemoteFeastSaver(
    rpc: (fn, params) => client.rpc<Object?>(fn, params: params),
    db: db,
    householdId: householdId,
    uploads: uploads,
  );

  final FeastRpc _rpc;
  final SqliteConnection _db;
  final String _householdId;
  final FeastUploadWait _uploads;
  final Duration _lands;

  @override
  Future<void> save({
    required String feastId,
    required DateTime weekStart,
    required int dayOfWeek,
    required FeastDraft draft,
  }) async {
    // Offline, nothing is sent: the cook hears so at once.
    if (await _uploads(feastSaveUploads) == FeastUploads.offline) {
      throw const FeastUnreachable('offline');
    }
    final Object? answer;
    try {
      answer = await _rpc('feast_save', {
        'p_feast': feastId,
        'p_household': _householdId,
        'p_week_start': isoDateOf(weekStart),
        'p_day': dayOfWeek,
        'p_draft': feastSaveDraft(draft),
      }).timeout(feastCallDeadline);
    } on PostgrestException catch (e) {
      throw FeastSaveRefused(switch (e.code) {
        '23514' => FeastSaveRefusal.planning,
        'P0002' => FeastSaveRefusal.gone,
        _ => FeastSaveRefusal.other,
      }, e);
    } on Object catch (e) {
      // No network, no answer in time: nothing was saved.
      throw FeastUnreachable(e);
    }
    final saved = switch (answer) {
      {'updated_at': final String at} => DateTime.tryParse(at),
      _ => null,
    };
    if (saved != null) await _landed(feastId, saved);
  }

  /// Waits, at most [_lands], for the feast saved at [saved] to be here.
  Future<void> _landed(String feastId, DateTime saved) async {
    try {
      await _db
          .watch(
            'SELECT updated_at FROM feast WHERE id = ?',
            parameters: [feastId],
          )
          .firstWhere((rows) {
            final at = rows.isEmpty
                ? null
                : DateTime.tryParse('${rows.first['updated_at']}');
            return at != null && !at.isBefore(saved);
          })
          .timeout(_lands);
    } on TimeoutException {
      // Saved on the server; the rows come down when sync gets to them.
    }
  }
}

/// The form's [draft] as `feast_save` reads it.
Map<String, Object?> feastSaveDraft(FeastDraft draft) => {
  'name': draft.name.trim(),
  'meal_slot': draft.mealSlot.trim(),
  'eat_at': formatClock(draft.eatAt),
  'eaters': draft.eaterIds,
  'guests': draft.guests,
  'cooks': feastCooksClamped(draft.cooks),
  'servings': draft.servings < 1 ? 1 : draft.servings,
  'scale_to_recipe_id': draft.scaleToDish?.recipeId,
  'dishes': [for (final d in draft.dishes) d.recipeId],
};
