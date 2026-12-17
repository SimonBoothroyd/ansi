/// The feast's data layer, wired.
library;

import 'dart:async';

import 'package:powersync/powersync.dart' show PowerSyncDatabase, SyncStatus;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/sync/database.dart';
import '../../../core/sync/session.dart';
import '../../planning/data/planning_providers.dart';
import '../../recipes/data/recipe_providers.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_run.dart';
import '../domain/feast_saver.dart';
import 'feast_repository_impl.dart';
import 'feast_run_repository_impl.dart';
import 'feast_saver_impl.dart';

part 'feast_providers.g.dart';

/// This home's feasts and their plans.
@Riverpod(keepAlive: true)
FeastRepository feastRepository(Ref ref) => SqliteFeastRepository(
  ref.watch(databaseProvider),
  householdId: ref.watch(currentHouseholdIdProvider),
);

/// The feast form's save, through the server.
@Riverpod(keepAlive: true)
FeastSaver feastSaver(Ref ref) => RemoteFeastSaver.supabase(
  ref.watch(supabaseClientProvider),
  db: ref.watch(databaseProvider),
  householdId: ref.watch(currentHouseholdIdProvider),
  uploads: ref.watch(feastSyncSignalsProvider).uploads,
);

/// This home's kitchen.
@Riverpod(keepAlive: true)
HomeKitchenRepository homeKitchenRepository(Ref ref) =>
    SqliteHomeKitchenRepository(
      ref.watch(databaseProvider),
      householdId: ref.watch(currentHouseholdIdProvider),
    );

/// This phone's name for itself on a run it asks for: its sync client id,
/// which lasts as long as the install's database.
@Riverpod(keepAlive: true)
Future<String> feastDevice(Ref ref) =>
    ref.watch(powerSyncDatabaseProvider).getClientId();

/// The runs of this home's feasts, on the server: read, started and
/// answered online, never through sync.
@Riverpod(keepAlive: true)
FeastRunRepository feastRunRepository(Ref ref) =>
    RemoteFeastRunRepository.supabase(
      ref.watch(supabaseClientProvider),
      db: ref.watch(databaseProvider),
      device: () => ref.read(feastDeviceProvider.future),
    );

/// What the feast's planning needs from sync: whether this device has
/// caught up with the server, whether its own writes have gone up, and when
/// the network comes back.
abstract interface class FeastSyncSignals {
  /// Waits, up to [within], for this device to have caught up: connected,
  /// a checkpoint since, nothing downloading. True once it has; false when
  /// the deadline passed first.
  Future<bool> catchUp(Duration within);

  /// Waits, up to [within], for this device's queued writes to upload.
  /// Answers at once when it is offline.
  Future<FeastUploads> uploads(Duration within);

  /// Fires each time the connection to the server comes back.
  Stream<void> backOnline();
}

/// [FeastSyncSignals] over this install's sync status.
@Riverpod(keepAlive: true)
FeastSyncSignals feastSyncSignals(Ref ref) =>
    _PowerSyncSignals(ref.watch(powerSyncDatabaseProvider));

class _PowerSyncSignals implements FeastSyncSignals {
  const _PowerSyncSignals(this._db);

  final PowerSyncDatabase _db;

  @override
  Future<bool> catchUp(Duration within) async {
    if (feastCaughtUp(_db.currentStatus)) return true;
    try {
      await _db.statusStream.firstWhere(feastCaughtUp).timeout(within);
      return true;
    } on Object {
      // The deadline passed, or the status stream closed (signed out).
      return false;
    }
  }

  @override
  Future<FeastUploads> uploads(Duration within) => feastUploadsOf(_db, within);

  @override
  Stream<void> backOnline() {
    var was = _db.currentStatus.connected;
    return _db.statusStream
        .where((s) {
          final back = s.connected && !was;
          was = s.connected;
          return back;
        })
        .map((_) {});
  }
}

/// Waits, up to [within], for [db]'s queued writes to upload: done once the
/// queue is empty, offline at once when it is not connected, pending when
/// the deadline passes first.
Future<FeastUploads> feastUploadsOf(
  PowerSyncDatabase db,
  Duration within,
) async {
  final deadline = DateTime.now().add(within);
  while (await db.getNextCrudTransaction() != null) {
    if (!db.currentStatus.connected) return FeastUploads.offline;
    if (!DateTime.now().isBefore(deadline)) return FeastUploads.pending;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  return FeastUploads.done;
}

/// Whether [status] says this device has caught up with the server.
bool feastCaughtUp(SyncStatus status) =>
    status.connected && !status.downloading && (status.hasSynced ?? false);

/// The feast planner, wired to this home, this phone and whoever is signed
/// in.
@Riverpod(keepAlive: true)
Future<FeastPlanner> feastPlanner(Ref ref) async {
  final recipes = ref.watch(recipeRepositoryProvider);
  final variants = ref.watch(weekVariantRepositoryProvider);
  final planning = ref.watch(planningRepositoryProvider);
  return FeastPlanner(
    feasts: ref.watch(feastRepositoryProvider),
    kitchens: ref.watch(homeKitchenRepositoryProvider),
    runs: ref.watch(feastRunRepositoryProvider),
    sources: FeastPlannerSources(
      recipe: (id) => recipes.watchRecipe(id).first,
      overrides: (weekStart) => variants.watchWeekOverrides(weekStart).first,
      memberNames: () async => {
        for (final m in await planning.watchMembers().first)
          m.id: m.displayName,
      },
    ),
    device: await ref.watch(feastDeviceProvider.future),
    memberId: ref.watch(currentMemberIdProvider),
  );
}
