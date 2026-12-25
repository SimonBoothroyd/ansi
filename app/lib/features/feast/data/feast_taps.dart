/// A feast's taps made away from its page: a notification's button, the
/// timers' dock, another device's push. Each reads the feast afresh and
/// writes what the same tap on the page would.
library;

import '../domain/feast_live.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_steps.dart';

/// [feastId] as the kitchen has it, or null when it or its plan is not on
/// this device, or cannot be read. Missing here means *not here yet*: it
/// waits for [caughtUp] and reads again.
Future<FeastDay?> readFeastDay(
  FeastRepository feasts,
  String feastId, {
  Future<bool> Function()? caughtUp,
}) async {
  Future<FeastDay?> read() async {
    final feast = await feasts.watchFeast(feastId).first;
    final record = await feasts.loadPlan(feastId);
    if (feast == null || record == null || !record.hasPlan) return null;
    return FeastDay.of(
      day: feast.day,
      setup: record.setup,
      plan: record.plan,
      live: await feasts.watchLive(feastId).first,
    );
  }

  try {
    final here = await read();
    if (here != null || caughtUp == null || !await caughtUp()) return here;
    return await read();
  } on FormatException {
    return null;
  }
}

/// *It's in*, from a notification: [taskId] starts now, unless someone has
/// said so already. False when the feast never came, so nothing was kept.
Future<bool> startFeastStep({
  required FeastRepository feasts,
  required DateTime now,
  required String feastId,
  required String taskId,
  Future<bool> Function()? caughtUp,
}) async {
  final day = await readFeastDay(feasts, feastId, caughtUp: caughtUp);
  if (day == null) return false;
  final step = feastSteps(
    day.plan,
  ).where((s) => s.task.id == taskId && s.starts).firstOrNull;
  if (step == null || day.live.isTicked(taskId) || day.live.isStarted(taskId)) {
    return true;
  }
  await feasts.tap(feastId, feastTapOf(step, day.at(now)), at: now);
  return true;
}

/// What ending [taskId]'s timer says at [now]: *It's out*, or, once something
/// heating has run its time, *It's in* for what goes in after it. Null when
/// someone has said it already, or the plan no longer has it.
FeastTap? feastEndTap(FeastDay day, String taskId, DateTime now) {
  final task = day.plan.taskById(taskId);
  if (task == null || day.live.isTicked(taskId)) return null;
  final kitchen = day.at(now);
  final end = feastEndOf(task, day.plan);
  final goesOn =
      end.before?.id == taskId &&
      !now.isBefore(day.live.endOf(task, day.day)) &&
      !day.live.isStarted(end.task.id);
  return goesOn
      ? kitchen.starting(end.task, before: task)
      : kitchen.finishing(task);
}

/// A feast timer ended from its notification ([feastEndTap]). False when the
/// feast never came.
Future<bool> endFeastTimer({
  required FeastRepository feasts,
  required DateTime now,
  required String feastId,
  required String taskId,
  Future<bool> Function()? caughtUp,
}) async {
  final day = await readFeastDay(feasts, feastId, caughtUp: caughtUp);
  if (day == null) return false;
  final tap = feastEndTap(day, taskId, now);
  if (tap != null) await feasts.tap(feastId, tap, at: now);
  return true;
}

/// [minutes] more on [taskId]'s timer, everywhere, and what waits on it
/// later by what that costs. On a timer already over it is [minutes] whole
/// ones from now. False when the feast never came; true otherwise, a job
/// already ticked or gone included.
Future<bool> extendFeastTimer({
  required FeastRepository feasts,
  required DateTime now,
  required String feastId,
  required String taskId,
  int minutes = 1,
  Future<bool> Function()? caughtUp,
}) async {
  final day = await readFeastDay(feasts, feastId, caughtUp: caughtUp);
  if (day == null) return false;
  final task = day.plan.taskById(taskId);
  if (task == null || day.live.isTicked(taskId)) return true;
  final more = feastExtraMinutes(
    end: day.live.endOf(task, day.day),
    now: now,
    add: minutes,
  );
  await feasts.extend(
    feastId,
    taskId,
    minutes: more,
    at: now,
    move: day.at(now).extending(task, more),
  );
  return true;
}
