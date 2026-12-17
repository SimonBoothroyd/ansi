/// The feast form's save, answered by the server: the feast and its dishes
/// are validated and written there in one transaction, so a refused save is
/// an answer on the form, with the cook's edits still in it, and never a
/// change taken back later. Nothing is written on the device: the rows come
/// down by sync once the server has them.
library;

import 'feast.dart';

/// Saves the feast form. One method, behind an interface so tests and the
/// smoke stand in for the server.
// ignore: one_member_abstracts
abstract interface class FeastSaver {
  /// Saves [draft] as feast [feastId]: a new feast on day [dayOfWeek] of
  /// the week beginning [weekStart], or the one already under that id. The
  /// same save sent twice makes one feast. Resolves once the server has it
  /// (and, within a moment, this device); throws [FeastSaveRefused], or
  /// `FeastUnreachable` when the server could not be reached.
  Future<void> save({
    required String feastId,
    required DateTime weekStart,
    required int dayOfWeek,
    required FeastDraft draft,
  });
}

/// Why the server would not save the feast.
enum FeastSaveRefusal {
  /// Claude is planning the feast, and the change touches what it plans
  /// from.
  planning,

  /// The feast has been taken off the Week.
  gone,

  /// Anything else the server refused.
  other,
}

/// The server's refusal of a save.
class FeastSaveRefused implements Exception {
  const FeastSaveRefused(this.why, [this.cause]);

  final FeastSaveRefusal why;

  /// What the server said, for *Copy details*.
  final Object? cause;

  @override
  String toString() => 'FeastSaveRefused($why, $cause)';
}

/// How this device's queued writes stand after a wait for them.
enum FeastUploads {
  /// Nothing is waiting to upload.
  done,

  /// Some are still waiting, past the deadline.
  pending,

  /// This device is offline, so they won't go up now.
  offline,
}
