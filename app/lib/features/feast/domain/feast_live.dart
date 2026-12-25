/// A feast being cooked: what has started and what is done, how the plan
/// moved for it, and what the kitchen does next. Pure Dart.
///
/// Nothing here writes the saved plan. Everything the kitchen does is a small
/// row of its own, and the live plan is the saved one with all of them
/// replayed over it ([FeastLive.apply]), so every phone draws the same times.
/// A start says when something went in, and its whole time runs from there; a
/// tick says a job is done, or that what cooked is out; an edit changes a
/// task or moves it. What starts late moves everything not started, and
/// dinner, by what it costs ([FeastKitchenNow]): that is a nudge, which never
/// replans.
library;

import 'package:meta/meta.dart';

import 'feast_plan.dart';
import 'feast_setup.dart';

/// One slide of the plan: everything not yet started moved by [minutes],
/// later when positive; what had started, or was ticked, [kept] where it was.
@immutable
class FeastNudge {
  const FeastNudge({
    required this.id,
    required this.minutes,
    required this.kept,
    required this.at,
  });

  final String id;
  final int minutes;

  /// The task ids that stayed put: what is cooking stays where it is.
  final Set<String> kept;

  /// When it was made, which orders it among the others.
  final DateTime at;
}

/// One edit of the plan by a cook: the tasks it changed, as they are after
/// it, and when dinner is, if that moved.
@immutable
class FeastEdit {
  const FeastEdit({
    required this.id,
    required this.at,
    this.changes = const {},
    this.serveAt,
  });

  final String id;

  /// When it was made, which orders it among the others.
  final DateTime at;

  /// Each task it changed or added, by id; null for one it removed. Times
  /// are the plan's own, before any nudge or extra minute: those are added
  /// over an edit as they are over the saved plan.
  final Map<String, FeastTask?> changes;

  /// When dinner is, before any nudge; null when the edit left it.
  final int? serveAt;
}

/// What the kitchen has done to a plan so far: what it has started and
/// ticked off, what moved for it, the minutes its timers were given
/// (*+1 min*) and the cooks' edits.
@immutable
class FeastLive {
  const FeastLive({
    this.ticks = const {},
    this.nudges = const [],
    this.extended = const {},
    this.starts = const {},
    this.edits = const [],
  });

  static const none = FeastLive();

  /// When each ticked task was ticked, by its id.
  final Map<String, DateTime> ticks;

  /// In the order they were made.
  final List<FeastNudge> nudges;

  /// The minutes added to each task's timer, by its id: it ends later, and
  /// starts where it did.
  final Map<String, int> extended;

  /// When each task that runs on a timer was started, by its id: *It's in*.
  /// Nothing starts by itself but a rest whose wait is over, which is
  /// started by the tap that ended the wait.
  final Map<String, DateTime> starts;

  /// In the order they were made.
  final List<FeastEdit> edits;

  bool isTicked(String taskId) => ticks.containsKey(taskId);
  bool isStarted(String taskId) => starts.containsKey(taskId);

  /// How far what has not started has moved, in all, and dinner with it.
  int get nudgedBy => nudges.fold(0, (sum, n) => sum + n.minutes);

  /// How far [taskId] has moved: every nudge that did not keep it.
  int nudgedFor(String taskId) => nudges.fold(
    0,
    (sum, n) => n.kept.contains(taskId) ? sum : sum + n.minutes,
  );

  /// [plan] with the cooks' edits over it, and nothing else.
  FeastPlan edited(FeastPlan plan) {
    if (edits.isEmpty) return plan;
    final changed = <String, FeastTask?>{for (final e in edits) ...e.changes};
    final there = {for (final t in plan.tasks) t.id};
    return FeastPlan(
      tasks: [
        for (final t in plan.tasks)
          if (!changed.containsKey(t.id)) t else ?changed[t.id],
        for (final MapEntry(:key, :value) in changed.entries)
          if (!there.contains(key)) ?value,
      ],
    );
  }

  /// [plan] as the kitchen has it on [day]: edited, then moved by every
  /// nudge, each timer's extra minutes added, and everything started where
  /// it started.
  FeastPlan apply(FeastPlan plan, {required DateTime day}) => FeastPlan(
    tasks: [
      for (final t in edited(plan).tasks)
        t.copyWith(
          start: switch (starts[t.id]) {
            final at? => feastMinuteOf(at, day),
            null => t.start + nudgedFor(t.id),
          },
          minutes: switch (t.minutes + (extended[t.id] ?? 0)) {
            final m when m > 0 => m,
            _ => 0,
          },
        ),
    ],
  );

  /// When dinner is now, for a plan made for [planned]: where the last edit
  /// put it, moved with the plan.
  int serveAt(int planned) {
    var at = planned;
    for (final e in edits) {
      at = e.serveAt ?? at;
    }
    return at + nudgedBy;
  }

  /// The ticks as minutes since [day]'s midnight, for the Now card.
  Map<String, int> ticksOn(DateTime day) => {
    for (final MapEntry(:key, :value) in ticks.entries)
      key: feastMinuteOf(value, day),
  };

  /// The moment [task] (of the live plan) ends: the whole of its time from
  /// the tap that started it, to the second, or its planned end.
  DateTime endOf(FeastTask task, DateTime day) => switch (starts[task.id]) {
    final at? => at.toLocal().add(Duration(minutes: task.minutes)),
    null => DateTime(
      day.year,
      day.month,
      day.day,
    ).add(Duration(minutes: task.end)),
  };
}

/// How many minutes a press adds to a timer that ends at [end], pressed at
/// [now]: [add], or, on a timer already over, enough that [add] whole
/// minutes are left from now. The plan keeps whole minutes, so an overdue
/// press may give a few seconds more.
int feastExtraMinutes({
  required DateTime end,
  required DateTime now,
  int add = 1,
}) {
  final over = now.difference(end);
  if (over.isNegative) return add;
  final seconds = over.inSeconds + add * 60;
  return (seconds + 59) ~/ 60;
}

/// [at] as minutes since [day]'s midnight, in local time: negative before
/// the day, past a day's minutes after it.
int feastMinuteOf(DateTime at, DateTime day) =>
    at.toLocal().difference(DateTime(day.year, day.month, day.day)).inMinutes;

/// What one tap says: what is done and what has started by it, and how far
/// it moves the rest of the plan.
@immutable
class FeastTap {
  const FeastTap({
    required this.cause,
    this.finishes = const {},
    this.starts = const {},
    this.slip = 0,
    this.kept = const {},
  });

  /// The task tapped, which names the slip it causes: tapping it again
  /// writes the same rows.
  final String cause;

  /// The tasks it ticks off.
  final Set<String> finishes;

  /// The tasks whose timers it starts: its own, or the rests that waited
  /// only on what it finished.
  final Set<String> starts;

  /// How many minutes everything not started moves later, and dinner with
  /// it. Zero when the tap cost nothing.
  final int slip;

  /// What stays where it is while the rest moves.
  final Set<String> kept;

  /// What names the slip it causes. A job on a timer can be started late and
  /// then finished late, and each may move the plan.
  String get slipKey =>
      starts.contains(cause) ? 'start:$cause' : 'finish:$cause';
}

/// The kitchen at one moment, for working out what a tap does.
@immutable
class FeastKitchenNow {
  const FeastKitchenNow({
    required this.plan,
    required this.live,
    required this.serveAt,
    required this.now,
  });

  /// The live plan ([FeastLive.apply]) and what made it.
  final FeastPlan plan;
  final FeastLive live;

  /// When dinner is now ([FeastLive.serveAt]).
  final int serveAt;

  /// Minutes since the feast day's midnight.
  final int now;

  /// Ticked, or a rest or a warm-up whose time has run.
  bool isDone(FeastTask t) =>
      live.isTicked(t.id) ||
      (live.isStarted(t.id) &&
          t.kind == FeastTaskKind.passive &&
          (t.station == null || t.isWarmUp) &&
          t.end <= now);

  /// *It's in*, on [task]: its timer runs from now. What heated in its place
  /// for it ([before]) is done with the same tap, and so is the oven's
  /// warming, if nobody said it was on: something is in it.
  FeastTap starting(FeastTask task, {FeastTask? before}) => _tap(
    task.id,
    finishes: {
      ?before?.id,
      for (final t in plan.tasks)
        if (t.id != task.id &&
            t.isWarmUp &&
            _sameOven(t, task) &&
            t.start <= task.start &&
            !live.isStarted(t.id) &&
            !live.isTicked(t.id))
          t.id,
    },
    starts: {task.id: task.movedTo(now)},
  );

  /// *It's out*, or a tick, on [task]: the rests that waited only on it
  /// start.
  FeastTap finishing(FeastTask task) => _tap(task.id, finishes: {task.id});

  /// [minutes] more for [task]: how far that moves the rest.
  FeastTap extending(FeastTask task, int minutes) {
    final (:slip, :kept) = _moving({task.id: task.lengthenedBy(minutes)});
    return FeastTap(cause: task.id, slip: slip, kept: kept);
  }

  /// What takes back [task]'s tick, or its start when it is not ticked, and
  /// all that the same tap did. One tap writes one instant everywhere.
  FeastTap undoing(FeastTask task) {
    final ticked = live.ticks[task.id];
    final at = ticked ?? live.starts[task.id];
    Set<String> then(Map<String, DateTime> of) => {
      for (final MapEntry(:key, :value) in of.entries)
        if (at != null && value.isAtSameMomentAs(at)) key,
    };
    final starts = then(live.starts);
    return FeastTap(cause: task.id, finishes: then(live.ticks), starts: starts);
  }

  FeastTap _tap(
    String cause, {
    required Set<String> finishes,
    Map<String, FeastTask> starts = const {},
  }) {
    final all = {
      ...starts,
      for (final t in plan.tasks)
        if (t.kind == FeastTaskKind.passive &&
            t.station == null &&
            t.minutes > 0 &&
            t.after.any(finishes.contains) &&
            !live.isStarted(t.id) &&
            !live.isTicked(t.id) &&
            t.after.every(
              (id) => switch (plan.taskById(id)) {
                null => true,
                final d => finishes.contains(id) || isDone(d),
              },
            ))
          t.id: t.movedTo(now),
    };
    final (:slip, :kept) = _moving(all, done: finishes);
    return FeastTap(
      cause: cause,
      finishes: finishes,
      starts: all.keys.toSet(),
      slip: slip,
      kept: kept,
    );
  }

  /// How far everything not started has to move for the [changed] tasks as
  /// they now are: until nothing starts before what it waits on has ended,
  /// or in a place still taken, and dinner is not before the last of them.
  /// Never earlier: a start before its time moves nothing.
  ({int slip, Set<String> kept}) _moving(
    Map<String, FeastTask> changed, {
    Set<String> done = const {},
  }) {
    final kept = {
      ...live.starts.keys,
      ...live.ticks.keys,
      ...changed.keys,
      ...done,
    };
    for (final t in plan.tasks) {
      // A job in someone's hands stays, unless it waits on what changed.
      if (t.kind == FeastTaskKind.hands &&
          t.start <= now &&
          !t.after.any(changed.containsKey)) {
        kept.add(t.id);
      }
    }
    var slip = 0;
    void atLeast(int minutes) {
      if (minutes > slip) slip = minutes;
    }

    for (final x in changed.values) {
      final was = plan.taskById(x.id)!;
      atLeast(x.end - serveAt);
      for (final t in plan.tasks) {
        if (kept.contains(t.id)) continue;
        final waits =
            t.after.contains(x.id) ||
            (_samePlace(t.station, x.station) && t.start >= was.start) ||
            (x.isWarmUp && _sameOven(t, x) && t.start >= was.end);
        if (waits) atLeast(x.end - t.start);
      }
    }
    return (slip: slip, kept: slip == 0 ? const {} : kept);
  }
}

bool _samePlace(FeastStation? a, FeastStation? b) => switch ((a, b)) {
  (final OvenStation a, final OvenStation b) =>
    a.ovenId == b.ovenId && a.shelf == b.shelf,
  (final HobStation a, final HobStation b) => a.ring == b.ring,
  _ => false,
};

bool _sameOven(FeastTask a, FeastTask b) => switch ((a.station, b.station)) {
  (final OvenStation a, final OvenStation b) => a.ovenId == b.ovenId,
  _ => false,
};

/// A saved plan as the kitchen has it on [day]: what the page draws, the
/// timers follow and a tap is worked out from.
@immutable
class FeastDay {
  const FeastDay._({
    required this.day,
    required this.setup,
    required this.saved,
    required this.plan,
    required this.live,
  });

  /// Throws a [FormatException] for a plan or a setup this build cannot
  /// read.
  factory FeastDay.of({
    required DateTime day,
    required Object? setup,
    required Object? plan,
    required FeastLive live,
  }) {
    final read = FeastSetup.fromJson(setup);
    final saved = FeastPlan.fromJson(plan);
    return FeastDay._(
      day: day,
      setup: read.servingAt(live.serveAt(read.serveAt)),
      saved: saved,
      plan: live.apply(saved, day: day),
      live: live,
    );
  }

  final DateTime day;

  /// The setup, with dinner where it is now.
  final FeastSetup setup;

  /// The plan as it was made.
  final FeastPlan saved;

  /// The plan as the kitchen has it now.
  final FeastPlan plan;
  final FeastLive live;

  /// Whether [now] is on the feast's day.
  bool isToday(DateTime now) =>
      now.year == day.year && now.month == day.month && now.day == day.day;

  FeastKitchenNow at(DateTime now) => FeastKitchenNow(
    plan: plan,
    live: live,
    serveAt: setup.serveAt,
    now: feastMinuteOf(now, day),
  );
}
