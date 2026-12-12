/// The pieces of a phone following its person's move (ADR-0020 §3): the
/// roster row that says where they live, and the hand-driven upload that
/// runs while syncing down is stopped.
///
/// `SessionController` (`session.dart`) puts them in order: notice, stop
/// syncing down, upload the queue, clear, re-sync. The whole sequence:
/// `docs/design-docs/households-and-homes.md` §4.
library;

import 'package:powersync/powersync.dart';

/// This person's own roster row: whether they are here (0062's `here`) and,
/// once the server records one home per person, the home they live in
/// (`lives_in`). Selected with `updated_at`, so a change to either is a new
/// emission of the watch.
const ownRosterRowSql =
    'SELECT here, lives_in, updated_at FROM household_member '
    'WHERE id = ? AND deleted_at IS NULL';

/// Whether [row] (one [ownRosterRowSql] result) says its person lives in a
/// home other than [home], the one this phone shows.
///
/// `lives_in` decides when the server sends it. Before that, `here` = 0
/// says the person chose another home elsewhere; null (a row synced before
/// 0062) reads as here.
bool livesElsewhere(Map<String, Object?> row, String home) {
  final livesIn = row['lives_in'];
  if (livesIn is String && livesIn.isNotEmpty) return livesIn != home;
  return row['here'] == 0;
}

/// The value that tells one roster emission from the next, so the same row
/// is acted on once.
String rosterSignature(Map<String, Object?> row) =>
    '${row['here']}|${row['lives_in']}|${row['updated_at']}';

/// Uploads [db]'s queue through [connector] by hand, one transaction at a
/// time, while PowerSync is disconnected and nothing syncs down. True when
/// the queue is empty.
///
/// False the moment a transaction does not go up: the connector threw (it
/// rethrows only what is worth retrying, such as no network) or left it
/// queued. A write the server refuses outright is the connector's to drop
/// and report (`dropped_write.dart`), so it counts as gone and the upload
/// goes on. The queue is never cleared here.
Future<bool> uploadQueue(
  PowerSyncDatabase db,
  PowerSyncBackendConnector connector,
) async {
  while (true) {
    final next = await db.getNextCrudTransaction();
    if (next == null) return true;
    try {
      await connector.uploadData(db);
    } on Exception {
      return false;
    }
    final after = await db.getNextCrudTransaction();
    if (after != null && _sameTransaction(after, next)) return false;
  }
}

bool _sameTransaction(CrudTransaction a, CrudTransaction b) =>
    a.transactionId == b.transactionId &&
    a.crud.firstOrNull?.clientId == b.crud.firstOrNull?.clientId;
