/// The `SharedPreferences` keys this app writes per device: never synced, and
/// swept together on sign-out unless a prefix says it outlives the session.
///
/// These are viewing or connection facts about this phone, not household
/// data. The prefixes live here so `SharedPrefsHouseholdCache.clear` can sweep
/// a feature's keys without `core/` importing that feature.
library;

abstract final class DevicePrefs {
  /// `+ userId` → the household that user resolved to on this device, so a
  /// relaunch need not await the onboarding RPC.
  static const householdIdPrefix = 'ansi.household_id.';

  /// `+ bookId` → `true` while that book is folded shut on this device.
  /// Absent means expanded.
  static const bookCollapsedPrefix = 'ansi.book_collapsed.';

  /// `+ v1` → this phone's kitchen timers, as JSON, so a killed app finds
  /// them again (`features/timers`).
  static const cookTimersPrefix = 'ansi.cook_timers.';

  /// `+ notifications_asked` → set once the first timer has asked for
  /// notifications, so it is never asked twice.
  static const timerAlarmPrefix = 'ansi.timer_alarm.';

  /// `+ enabled` / `+ sent` → whether this phone sends its member's meals to
  /// Health Connect, and what it last sent there (`features/health`). Swept on
  /// sign-out: what was sent stays in Health Connect, which is the person's to
  /// manage.
  static const healthPrefix = 'ansi.health.';

  /// `+ welcome` / `+ notes` → whether this phone has had the welcome tour,
  /// and which release notes it has shown (`features/tour`). Not swept: the
  /// tour is seen per phone, so signing out must not replay it.
  static const tourPrefix = 'ansi.tour.';

  /// `+ device` → this device's `push_device` id while someone is signed in
  /// (`features/push`). Swept on sign-out, and read by the Android push
  /// service (`AnsiPushService.kt`), which shows nothing without it.
  static const pushPrefix = 'ansi.push.';

  /// Every prefix above that sign-out sweeps, in the order it sweeps them.
  static const sweptOnSignOut = [
    householdIdPrefix,
    bookCollapsedPrefix,
    cookTimersPrefix,
    healthPrefix,
    pushPrefix,
  ];
}
