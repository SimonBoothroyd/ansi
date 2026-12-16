/// A feast being cooked: the jobs ticked off, the nudges that slid the plan,
/// and what the kitchen does next. Pure Dart.
///
/// Nothing here moves the saved plan. A tick says a job is done; it moves
/// the Now card on, never the plan. A nudge slides every task not yet
/// started by its minutes, and the live plan is the saved one with every
/// nudge replayed over it in order ([FeastLive.apply]), so every phone draws
/// the same times. A nudge never replans: a clash it causes is for
/// `checkFeast` to show.
library;

import 'package:meta/meta.dart';

import 'feast_plan.dart';

/// One nudge: everything not yet started slid by [minutes], later when
/// positive; what had started, or was ticked, [kept] where it was.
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

  /// The task ids that stayed put: a running timer stays where it is.
  final Set<String> kept;

  /// When it was made, which orders it among the others.
  final DateTime at;
}

/// What the kitchen has done to a plan so far: its ticks, its nudges and
/// the minutes its timers were given (*+1 min*).
@immutable
class FeastLive {
  const FeastLive({
    this.ticks = const {},
    this.nudges = const [],
    this.extended = const {},
  });

  static const none = FeastLive();

  /// When each ticked task was ticked, by its id.
  final Map<String, DateTime> ticks;

  /// In the order they were made.
  final List<FeastNudge> nudges;

  /// The minutes added to each task's timer, by its id: it ends later, and
  /// starts where it did.
  final Map<String, int> extended;

  bool isTicked(String taskId) => ticks.containsKey(taskId);

  /// How far the nudges moved what has not started, in all.
  int get nudgedBy => nudges.fold(0, (sum, n) => sum + n.minutes);

  /// [plan] with every nudge replayed over it, in order, and each timer's
  /// extra minutes added.
  FeastPlan apply(FeastPlan plan) => nudges
      .fold(plan, (moved, n) => moved.nudged(n.minutes, started: n.kept))
      .extended(extended);

  /// The ticks as minutes since [day]'s midnight, for [feastNow].
  Map<String, int> ticksOn(DateTime day) => {
    for (final MapEntry(:key, :value) in ticks.entries)
      key: feastMinuteOf(value, day),
  };
}

/// How many minutes *+1 min* adds to a timer that ends at [end], pressed at
/// [now]: one, or, on a timer already over, enough that a whole minute is
/// left from now. The plan keeps whole minutes, so an overdue press may give
/// a few seconds more.
int feastExtraMinutes({required DateTime end, required DateTime now}) {
  final over = now.difference(end);
  if (over.isNegative) return 1;
  final seconds = over.inSeconds + 60;
  return (seconds + 59) ~/ 60;
}

/// [at] as minutes since [day]'s midnight, in local time: negative before
/// the day, past a day's minutes after it.
int feastMinuteOf(DateTime at, DateTime day) =>
    at.toLocal().difference(DateTime(day.year, day.month, day.day)).inMinutes;

/// What a nudge made at [now] leaves where it is: every task of [plan] (the
/// live plan) started by then, and every one ticked.
Set<String> feastKeptAt(
  FeastPlan plan, {
  required int now,
  required Set<String> ticked,
}) => {
  for (final t in plan.tasks)
    if (t.start <= now || ticked.contains(t.id)) t.id,
};

/// Jobs for hands that start together, as the Now card names them.
@immutable
class FeastJobs {
  const FeastJobs({required this.at, required this.tasks});

  /// When they start.
  final int at;
  final List<FeastTask> tasks;
}

enum FeastNowKind {
  /// A job is under way: the card names it and how far it is through.
  doing,

  /// A job ran past its end unticked: the card stays on it, in amber.
  over,

  /// A job was ticked before its end: the card says how far ahead, and
  /// what is next.
  ahead,

  /// Nobody's hands are needed until the next job.
  free,

  /// No job is left.
  done,
}

/// The kitchen's one Now card, and the soft *After that* card under it.
@immutable
class FeastNowCard {
  const FeastNowCard({
    required this.kind,
    this.jobs = const [],
    this.minutes = 0,
    this.progress,
    this.next,
    this.after,
    this.afterNext,
  });

  final FeastNowKind kind;

  /// [FeastNowKind.doing]: the jobs under way. [FeastNowKind.over]: the
  /// jobs past their end, the longest over first. [FeastNowKind.ahead]: the
  /// jobs still going at the same time (*Still going*), which may be none.
  final List<FeastTask> jobs;

  /// [FeastNowKind.doing]: the minutes left of the first job.
  /// [FeastNowKind.over]: how far over it is. [FeastNowKind.ahead]: how far
  /// ahead the tick was. [FeastNowKind.free]: the minutes free.
  final int minutes;

  /// How far through the job, or the free stretch, from 0 to 1; null when
  /// there is no bar to draw.
  final double? progress;

  /// The next jobs to start, after now.
  final FeastJobs? next;

  /// The jobs after those, for the *After that* card.
  final FeastJobs? after;

  /// And the jobs after those, its *then*.
  final FeastJobs? afterNext;
}

/// The Now card for [plan] (the live plan) at [now], minutes since the
/// feast day's midnight, with the jobs ticked at [ticked] (by id, in the
/// same minutes).
///
/// Only jobs for hands make the card: what cooks by itself is a timer. A
/// ticked job is done whenever its time; one unticked by its end keeps the
/// card on it ([FeastNowKind.over]) until someone ticks it. A tick before a
/// job's end says how far ahead, until the job's planned end comes round.
FeastNowCard feastNow(
  FeastPlan plan, {
  required int now,
  required Map<String, int> ticked,
}) {
  final jobs = [
    for (final t in plan.tasks)
      if (t.kind == FeastTaskKind.hands) t,
  ]..sort((a, b) => a.start.compareTo(b.start));
  final open = [
    for (final t in jobs)
      if (!ticked.containsKey(t.id)) t,
  ];
  final groups = _groupsAfter(open, now);
  FeastJobs? group(int i) => i < groups.length ? groups[i] : null;
  final under = [
    for (final t in open)
      if (t.start <= now && now < t.end) t,
  ]..sort((a, b) => a.end.compareTo(b.end));

  final over = [
    for (final t in open)
      if (t.end <= now) t,
  ]..sort((a, b) => a.end.compareTo(b.end));
  if (over.isNotEmpty) {
    return FeastNowCard(
      kind: FeastNowKind.over,
      jobs: over,
      minutes: now - over.first.end,
      next: group(0),
      after: group(1),
      afterNext: group(2),
    );
  }

  // The latest tick that beat its job's end, while that end is still to
  // come.
  FeastTask? early;
  var earlyAt = 0;
  for (final t in jobs) {
    final at = ticked[t.id];
    if (at == null || at >= t.end || now >= t.end) continue;
    if (early == null || at > earlyAt) {
      early = t;
      earlyAt = at;
    }
  }
  if (early != null) {
    return FeastNowCard(
      kind: FeastNowKind.ahead,
      jobs: under,
      minutes: early.end - earlyAt,
      next: group(0),
      after: group(1),
      afterNext: group(2),
    );
  }

  if (under.isNotEmpty) {
    final first = under.first;
    return FeastNowCard(
      kind: FeastNowKind.doing,
      jobs: under,
      minutes: first.end - now,
      progress: first.minutes == 0 ? 1 : (now - first.start) / first.minutes,
      next: group(0),
      after: group(1),
      afterNext: group(2),
    );
  }

  final next = group(0);
  if (next == null) return const FeastNowCard(kind: FeastNowKind.done);
  // Free since the last job before now ended, ticked or not.
  int? since;
  for (final t in jobs) {
    if (t.end <= now && (since == null || t.end > since)) since = t.end;
  }
  final stretch = since == null ? 0 : next.at - since;
  return FeastNowCard(
    kind: FeastNowKind.free,
    minutes: next.at - now,
    progress: stretch <= 0 ? null : (now - since!) / stretch,
    next: next,
    after: group(1),
    afterNext: group(2),
  );
}

/// The [open] jobs (in start order) still to start after [now], grouped by
/// their start.
List<FeastJobs> _groupsAfter(List<FeastTask> open, int now) {
  final out = <FeastJobs>[];
  for (final t in open) {
    if (t.start <= now) continue;
    if (out.isNotEmpty && out.last.at == t.start) {
      out.last.tasks.add(t);
    } else {
      out.add(FeastJobs(at: t.start, tasks: [t]));
    }
  }
  return out;
}

/// The plan's own timers (see [FeastTask.rings]) that should be running at
/// [now]: started, not yet ended, and not ticked. They start themselves.
List<FeastTask> feastTimersDue(
  FeastPlan plan, {
  required int now,
  required Set<String> ticked,
}) => [
  for (final t in plan.tasks)
    if (t.rings && t.start <= now && now < t.end && !ticked.contains(t.id)) t,
];

/// The jobs for hands whose start came round after [from] and by [to]
/// (minutes since the feast day's midnight) and that nobody has ticked:
/// each one's *start by* prompt.
List<FeastTask> feastJobsStarting(
  FeastPlan plan, {
  required int from,
  required int to,
  required Set<String> ticked,
}) => [
  for (final t in plan.tasks)
    if (t.kind == FeastTaskKind.hands &&
        from < t.start &&
        t.start <= to &&
        !ticked.contains(t.id))
      t,
]..sort((a, b) => a.start.compareTo(b.start));

/// [tasks]' words as one line: *Thicken the gravy, and push the Yorkshires’
/// centres down*. Each after the first starts lower case, and the first too
/// when the line goes [midSentence], unless its first word is a name in
/// capitals (two capitals running, as *OK*).
String feastJobsLine(List<FeastTask> tasks, {bool midSentence = false}) {
  final words = [
    for (final (i, t) in tasks.indexed)
      if (i == 0 && !midSentence) t.label else _lowerFirst(t.label),
  ];
  if (words.length < 2) return words.join();
  return '${words.sublist(0, words.length - 1).join(', ')}, and ${words.last}';
}

String _lowerFirst(String s) {
  if (s.length < 2) return s.toLowerCase();
  final second = s[1];
  if (second.toUpperCase() == second && second.toLowerCase() != second) {
    return s;
  }
  return s[0].toLowerCase() + s.substring(1);
}
