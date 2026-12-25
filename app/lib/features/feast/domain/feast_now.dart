/// What the kitchen does now, and next: the page's one Now card, the
/// timers that run, and the prompts. Pure Dart.
library;

import 'package:meta/meta.dart';

import 'feast_live.dart';
import 'feast_plan.dart';
import 'feast_steps.dart';

/// Steps that come together, as the Now card names them.
@immutable
class FeastJobs {
  const FeastJobs({required this.at, required this.steps});

  /// When they come.
  final int at;
  final List<FeastStep> steps;
}

enum FeastNowKind {
  /// Something to put in or take out: the card asks for the one tap that
  /// says it is done.
  act,

  /// A job is under way: the card names it and how far it is through.
  doing,

  /// A job ran past its end unticked: the card stays on it, in amber.
  over,

  /// A job was ticked before its end: the card says how far ahead, and
  /// what is next.
  ahead,

  /// Nobody's hands are needed until the next step.
  free,

  /// No step is left.
  done,
}

/// The kitchen's one Now card, and the soft *After that* card under it.
@immutable
class FeastNowCard {
  const FeastNowCard({
    required this.kind,
    this.act,
    this.jobs = const [],
    this.minutes = 0,
    this.progress,
    this.next,
    this.after,
    this.afterNext,
  });

  final FeastNowKind kind;

  /// [FeastNowKind.act]: what to put in, or to take out.
  final FeastStep? act;

  /// [FeastNowKind.doing]: the jobs under way. [FeastNowKind.over]: the
  /// jobs past their end, the longest over first. [FeastNowKind.ahead]: the
  /// jobs still going at the same time (*Still going*), which may be none.
  final List<FeastStep> jobs;

  /// [FeastNowKind.act]: how long since it was due. [FeastNowKind.doing]:
  /// the minutes left of the first job. [FeastNowKind.over]: how far over it
  /// is. [FeastNowKind.ahead]: how far ahead the tick was.
  /// [FeastNowKind.free]: the minutes free.
  final int minutes;

  /// How far through the job, or the free stretch, from 0 to 1; null when
  /// there is no bar to draw.
  final double? progress;

  /// The next steps to come, or, beside [act], what else is due by now.
  final FeastJobs? next;

  /// The steps after those, for the *After that* card.
  final FeastJobs? after;

  /// And the steps after those, its *then*.
  final FeastJobs? afterNext;
}

/// The Now card for [kitchen], its ticks read as minutes of the feast's day
/// ([ticked], by id).
///
/// What has to come out leads, the longest waiting first; then what is due
/// to go in; then the jobs for hands. A ticked job is done whenever its
/// time; one unticked by its end keeps the card on it ([FeastNowKind.over])
/// until someone ticks it. A tick before a job's end says how far ahead,
/// until the job's planned end comes round. A rest that starts with the tap
/// before it is nobody's to do, so it is never named.
FeastNowCard feastNow(
  FeastKitchenNow kitchen, {
  required Map<String, int> ticked,
}) {
  final now = kitchen.now;
  final steps = [
    for (final s in feastSteps(kitchen.plan))
      if (!feastStartsItself(s, kitchen)) (s, feastStepState(s, kitchen)),
  ];
  final out = [
    for (final (s, state) in steps)
      if (state == FeastStepState.timeUp) s,
  ]..sort((a, b) => a.task.end.compareTo(b.task.end));
  final act =
      out.firstOrNull ??
      steps
          .where((e) => e.$1.starts && e.$2 == FeastStepState.due)
          .firstOrNull
          ?.$1;
  // What comes next: beside something to tap now, whatever else is due by
  // now too; and never the way out of what should be in and is not, whose
  // time nobody knows yet.
  bool ahead(FeastStep s, FeastStepState state) {
    if (state == FeastStepState.done || s == act) return false;
    final t = s.task;
    if (s.at > now) {
      return s.kind != FeastStepKind.takeOut ||
          t.start > now ||
          kitchen.live.isStarted(t.id);
    }
    if (act == null) return false;
    return s.kind == FeastStepKind.hands
        ? now < t.end
        : state == FeastStepState.due || state == FeastStepState.timeUp;
  }

  final groups = <FeastJobs>[];
  for (final (s, state) in steps) {
    if (!ahead(s, state)) continue;
    if (groups.isNotEmpty && groups.last.at == s.at) {
      groups.last.steps.add(s);
    } else {
      groups.add(FeastJobs(at: s.at, steps: [s]));
    }
  }
  FeastJobs? group(int i) => i < groups.length ? groups[i] : null;
  FeastNowCard card(
    FeastNowKind kind, {
    FeastStep? act,
    List<FeastStep> jobs = const [],
    int minutes = 0,
    double? progress,
  }) => FeastNowCard(
    kind: kind,
    act: act,
    jobs: jobs,
    minutes: minutes,
    progress: progress,
    next: group(0),
    after: group(1),
    afterNext: group(2),
  );

  if (act != null) {
    final due = out.isEmpty ? act.at : act.task.end;
    return card(FeastNowKind.act, act: act, minutes: now - due);
  }

  final jobs = [
    for (final (s, _) in steps)
      if (s.kind == FeastStepKind.hands || s.kind == FeastStepKind.timed) s,
  ];
  final open = [
    for (final s in jobs)
      if (!ticked.containsKey(s.task.id)) s,
  ];
  final under = [
    for (final s in open)
      if (s.task.start <= now && now < s.task.end) s,
  ]..sort((a, b) => a.task.end.compareTo(b.task.end));
  final over = [
    for (final s in open)
      if (s.kind == FeastStepKind.hands && s.task.end <= now) s,
  ]..sort((a, b) => a.task.end.compareTo(b.task.end));
  if (over.isNotEmpty) {
    return card(
      FeastNowKind.over,
      jobs: over,
      minutes: now - over.first.task.end,
    );
  }

  // The latest tick that beat its job's end, while that end is still to
  // come.
  FeastTask? early;
  var earlyAt = 0;
  for (final s in jobs) {
    final t = s.task;
    final at = ticked[t.id];
    if (at == null || at >= t.end || now >= t.end) continue;
    if (early == null || at > earlyAt) {
      early = t;
      earlyAt = at;
    }
  }
  if (early != null) {
    return card(FeastNowKind.ahead, jobs: under, minutes: early.end - earlyAt);
  }

  if (under.isNotEmpty) {
    final first = under.first.task;
    return card(
      FeastNowKind.doing,
      jobs: under,
      minutes: first.end - now,
      progress: first.minutes == 0 ? 1 : (now - first.start) / first.minutes,
    );
  }

  final next = group(0);
  if (next == null) return const FeastNowCard(kind: FeastNowKind.done);
  // Free since the last thing the kitchen did: a job's end, ticked or not,
  // or something put in.
  int? since;
  for (final s in jobs) {
    final end = s.task.end;
    if (end <= now && (since == null || end > since)) since = end;
  }
  for (final (s, state) in steps) {
    if (s.kind != FeastStepKind.putIn || state != FeastStepState.done) continue;
    if (s.at <= now && (since == null || s.at > since)) since = s.at;
  }
  final stretch = since == null ? 0 : next.at - since;
  return card(
    FeastNowKind.free,
    minutes: next.at - now,
    progress: stretch <= 0 ? null : (now - since!) / stretch,
  );
}

/// Whether [s] is a rest that the tap before it will start: it waits on
/// something still to be done.
bool feastStartsItself(FeastStep s, FeastKitchenNow kitchen) =>
    s.kind == FeastStepKind.wait &&
    !kitchen.live.isStarted(s.task.id) &&
    !kitchen.live.isTicked(s.task.id) &&
    s.task.after.any((id) {
      final before = kitchen.plan.taskById(id);
      return before != null && !kitchen.isDone(before);
    });

/// The timers running, or run out and not yet said to be done: what
/// the kitchen has started and is not ticked, soonest to end first. A rest
/// or a warm-up whose time has run needs nobody, and is gone.
List<FeastTask> feastTimersRunning(FeastKitchenNow kitchen) => [
  for (final t in kitchen.plan.tasks)
    if (t.rings && kitchen.live.isStarted(t.id) && !kitchen.isDone(t)) t,
]..sort((a, b) => a.end.compareTo(b.end));

/// The steps whose time came round after [from] and by [to] (minutes since
/// the feast day's midnight) and that nobody has said are done: each one's
/// prompt. What a tap starts by itself, and what comes out (its timer rings
/// for it), prompt nobody.
List<FeastStep> feastStepsStarting(
  FeastKitchenNow kitchen, {
  required int from,
  required int to,
}) => [
  for (final s in feastSteps(kitchen.plan))
    if (s.kind != FeastStepKind.takeOut &&
        from < s.at &&
        s.at <= to &&
        !feastStartsItself(s, kitchen) &&
        !kitchen.live.isTicked(s.task.id) &&
        !kitchen.live.isStarted(s.task.id) &&
        // What heats for it rings as it comes round.
        !(s.before != null && kitchen.live.isStarted(s.before!.id)))
      s,
];

/// [steps]' words as one line: *Thicken the gravy, and push the Yorkshires’
/// centres down*. Each after the first starts lower case, and the first too
/// when the line goes [midSentence], unless its first word is a name in
/// capitals (two capitals running, as *OK*).
String feastJobsLine(List<FeastStep> steps, {bool midSentence = false}) {
  final words = [
    for (final (i, s) in steps.indexed)
      if (i == 0 && !midSentence) s.said else _lowerFirst(s.said),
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
