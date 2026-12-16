/// The feast on its day, kept going on this device: the plan's own timers
/// start themselves at their planned times, each job's *start by* prompt
/// fires as its start comes round, and a feast timer stopped is a tick.
///
/// It is armed by opening the plan's page on the feast's day, and stays
/// armed for the rest of the session, the page closed or not: whoever opened
/// the plan has the feast under way. Every reading of the time is the app's
/// [clockProvider], so a test pins it. Everything rings here only: another
/// device rings when it has the feast open too.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/observability/crash_sink.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../timers/data/timer_providers.dart';
import '../../timers/domain/cook_timer.dart';
import '../data/feast_providers.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_setup.dart';
import '../domain/feast_timeline.dart';

part 'feast_on_the_day.g.dart';

/// How often the kitchen looks at the clock between changes to the plan.
const kFeastOnTheDayEvery = Duration(seconds: 15);

/// The prompt's title and line for [task] of [timeline], due at its start.
({String title, String body}) feastStartByWords(
  FeastTimeline timeline,
  FeastTask task,
) => (
  title: task.label,
  body:
      '${timeline.dishTitle(task.dish)} · start by ${formatClock(task.start)}',
);

/// Armed: true. Watch it to arm the feast on this device.
@Riverpod(keepAlive: true)
class FeastOnTheDay extends _$FeastOnTheDay {
  Timer? _every;

  /// The last minute looked at, so each start is prompted once.
  int? _last;

  /// The jobs prompted, by id and start: a nudged job is a new start.
  final _prompted = <String>{};

  /// Timers stopped here whose tick is still on its way: not restarted.
  final _stopped = <String>{};

  /// Timers this kitchen stopped itself, for a tick from elsewhere: no tick
  /// is written back for them.
  final _stopping = <String>{};

  /// Timers this kitchen moved to the plan's end, by id, with that end: not
  /// a change the cook made.
  final _retimed = <String, DateTime>{};

  /// Timers the cook gave or took a minute here, whose extension is on its
  /// way: left alone until the plan has it.
  final _extending = <String>{};

  /// The feast, its plan and what the kitchen has done to it, as they come
  /// in. Read from the repository straight, as a runner that outlives the
  /// page may not hold the page's own reads.
  Feast? _feast;
  FeastPlanRecord? _record;
  FeastLive? _live;

  @override
  bool build(String feastId) {
    // Each arming starts fresh: a notifier may be kept across a rebuild.
    _last = null;
    _prompted.clear();
    _stopped.clear();
    _stopping.clear();
    _retimed.clear();
    _extending.clear();
    _feast = null;
    _record = null;
    _live = null;
    final repo = ref.watch(feastRepositoryProvider);
    final subs = [
      repo.watchFeast(feastId).listen((f) => _look(() => _feast = f)),
      repo.watchPlan(feastId).listen((r) => _look(() => _record = r)),
      repo
          .watchLive(feastId)
          .listen(
            (l) => _look(() {
              _live = l;
              _extending.clear();
            }),
          ),
    ];
    ref.onDispose(() {
      _every?.cancel();
      _every = null;
      for (final s in subs) {
        unawaited(s.cancel());
      }
    });
    ref.listen(cookTimersProvider, _onTimers);
    _every = Timer.periodic(kFeastOnTheDayEvery, (_) => _look());
    // Asked here, as the feast's timers are armed, never by a timer
    // starting itself out of the blue.
    ref.read(cookTimersProvider.notifier).askOnce();
    scheduleMicrotask(_look);
    return true;
  }

  /// What the kitchen reads, when everything has come in and it is the
  /// feast's day.
  ({
    Feast feast,
    FeastPlan plan,
    FeastTimeline timeline,
    FeastLive live,
    DateTime now,
    int minute,
  })?
  _read() {
    final feast = _feast;
    final record = _record;
    final live = _live;
    if (feast == null || record == null || !record.hasPlan || live == null) {
      return null;
    }
    final now = ref.read(clockProvider)();
    final day = feast.day;
    if (now.year != day.year || now.month != day.month || now.day != day.day) {
      return null;
    }
    final FeastPlan plan;
    final FeastTimeline timeline;
    try {
      plan = live.apply(FeastPlan.fromJson(record.plan));
      timeline = FeastTimeline.of(FeastSetup.fromJson(record.setup), plan);
    } on FormatException {
      return null;
    }
    return (
      feast: feast,
      plan: plan,
      timeline: timeline,
      live: live,
      now: now,
      minute: feastMinuteOf(now, day),
    );
  }

  /// Looks at the clock and the plan, after [change] if it brings one in.
  void _look([void Function()? change]) {
    if (!ref.mounted) return;
    change?.call();
    final read = _read();
    if (read == null) {
      _last = null;
      return;
    }
    final (:feast, :plan, :timeline, :live, :now, :minute) = read;
    final timers = ref.read(cookTimersProvider.notifier);
    final ticked = live.ticks.keys.toSet();
    _stopped.removeWhere(ticked.contains);

    // A ticked task's timer stops, wherever it was ticked.
    for (final t in ref.read(cookTimersProvider).byId.values) {
      final f = t.feast;
      if (f == null || f.feastId != feastId || !ticked.contains(f.taskId)) {
        continue;
      }
      _stopping.add(t.id);
      timers.stop(t.id);
    }

    final dayStart = DateTime(now.year, now.month, now.day);

    // A held timer follows its plan's end, which *+1 min* anywhere moves.
    final byId = {for (final t in plan.tasks) t.id: t};
    for (final t in ref.read(cookTimersProvider).byId.values) {
      final f = t.feast;
      final held = t.endsAt;
      if (f == null || f.feastId != feastId || held == null) continue;
      if (_extending.contains(t.id)) continue;
      final task = byId[f.taskId];
      if (task == null) continue;
      final end = dayStart.add(Duration(minutes: task.end));
      if (held.isAtSameMomentAs(end)) continue;
      _retimed[t.id] = end;
      timers.retime(t.id, end);
    }

    for (final t in feastTimersDue(plan, now: minute, ticked: ticked)) {
      if (_stopped.contains(t.id)) continue;
      timers.startFeast(
        feast: CookTimerFeast(
          feastId: feastId,
          taskId: t.id,
          label: t.label,
          letter: timeline.letterOf(t.dish),
        ),
        recipeId: t.dish,
        dishTitle: timeline.dishTitle(t.dish),
        total: Duration(minutes: t.minutes),
        left: dayStart.add(Duration(minutes: t.end)).difference(now),
      );
    }

    // On arming, a job starting this very minute still prompts, and so it
    // does when the clock has been set back.
    final last = _last;
    final from = last == null || last > minute ? minute - 1 : last;
    for (final t in feastJobsStarting(
      plan,
      from: from,
      to: minute,
      ticked: ticked,
    )) {
      if (!_prompted.add('${t.id}@${t.start}')) continue;
      final words = feastStartByWords(timeline, t);
      timers.prompt(
        key: 'feast:${feast.id}:${t.id}:start',
        title: words.title,
        body: words.body,
      );
    }
    _last = minute;
  }

  /// A feast timer gone from the set was stopped: by the cook, which is a
  /// tick, or by this kitchen for a tick already made.
  void _onTimers(CookTimersState? before, CookTimersState after) {
    if (before == null) return;
    for (final t in before.byId.values) {
      final f = t.feast;
      if (f == null || f.feastId != feastId) continue;
      final kept = after.byId[t.id];
      if (kept != null) {
        _onMoved(t, kept);
        continue;
      }
      if (_stopping.remove(t.id)) continue;
      final read = _read();
      if (read == null || read.live.isTicked(f.taskId)) continue;
      _stopped.add(f.taskId);
      final crashes = ref.read(crashSinkProvider);
      unawaited(
        ref
            .read(feastRepositoryProvider)
            .setTick(feastId, f.taskId, done: true, at: read.now)
            .catchError((Object error, StackTrace stack) {
              debugPrint('feast: a stopped timer was not ticked: $error');
              crashes.note(error, stack);
            }),
      );
    }
  }

  /// A held feast timer whose end the cook moved here (*+1 min*, the sheet's
  /// ±1 min) moves the plan's end for it everywhere: an extension, rounded
  /// out to whole minutes, which this timer then follows.
  void _onMoved(CookTimer was, CookTimer now) {
    final from = was.endsAt;
    final to = now.endsAt;
    if (from == null || to == null || from.isAtSameMomentAs(to)) return;
    if (_retimed[now.id] case final end? when end.isAtSameMomentAs(to)) {
      _retimed.remove(now.id);
      return;
    }
    final read = _read();
    final f = now.feast!;
    if (read == null || read.live.isTicked(f.taskId)) return;
    final seconds = to.difference(from).inSeconds;
    final minutes = seconds > 0
        ? (seconds + 59) ~/ 60
        : -((-seconds + 59) ~/ 60);
    if (minutes == 0) return;
    _extending.add(now.id);
    final crashes = ref.read(crashSinkProvider);
    unawaited(
      ref
          .read(feastRepositoryProvider)
          .extend(feastId, f.taskId, minutes: minutes, at: read.now)
          .catchError((Object error, StackTrace stack) {
            debugPrint('feast: a timer’s minute was not kept: $error');
            crashes.note(error, stack);
          }),
    );
  }
}
