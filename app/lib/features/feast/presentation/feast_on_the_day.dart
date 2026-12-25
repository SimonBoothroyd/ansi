/// The feast on its day, kept going on this device: whatever the kitchen has
/// started rings here as its time runs out, each step prompts as its time
/// comes round, and a feast timer stopped is a tick. Nothing starts by itself.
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
import '../data/feast_taps.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';
import '../domain/feast_now.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_steps.dart';
import '../domain/feast_timeline.dart';

part 'feast_on_the_day.g.dart';

/// How often the kitchen looks at the clock between changes to the plan.
const kFeastOnTheDayEvery = Duration(seconds: 15);

/// The prompt for [step], due now: what it is, and for something to put in,
/// the button that says it is.
({String title, String body, String? does}) feastStartByWords(
  FeastTimeline timeline,
  FeastStep step,
) {
  final dish = timeline.dishTitle(step.task.dish);
  final asks =
      step.kind == FeastStepKind.putIn || step.kind == FeastStepKind.warmUp;
  return (
    title: step.said,
    body: asks
        ? '$dish · tap “${step.does}” once it is'
        : '$dish · start by ${formatClock(step.at)}',
    does: asks ? step.does : null,
  );
}

/// Armed: true. Watch it to arm the feast on this device.
@Riverpod(keepAlive: true)
class FeastOnTheDay extends _$FeastOnTheDay {
  Timer? _every;

  /// The last minute looked at, so each start is prompted once.
  int? _last;

  /// The steps prompted, by id and time: a step moved is a new prompt.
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
  ({FeastDay day, FeastKitchenNow kitchen, DateTime now})? _read() {
    final feast = _feast;
    final record = _record;
    final live = _live;
    if (feast == null || record == null || !record.hasPlan || live == null) {
      return null;
    }
    final now = ref.read(clockProvider)();
    try {
      final day = FeastDay.of(
        day: feast.day,
        setup: record.setup,
        plan: record.plan,
        live: live,
      );
      return day.isToday(now)
          ? (day: day, kitchen: day.at(now), now: now)
          : null;
    } on FormatException {
      return null;
    }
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
    final (:day, :kitchen, :now) = read;
    final live = day.live;
    final timers = ref.read(cookTimersProvider.notifier);
    _stopped.removeWhere(live.isTicked);

    // A timer whose task is done, or was never started after all, stops,
    // wherever that was said. One that is held follows its end, which
    // *+1 min* anywhere moves.
    for (final t in ref.read(cookTimersProvider).byId.values) {
      final f = t.feast;
      if (f == null || f.feastId != feastId) continue;
      final task = day.plan.taskById(f.taskId);
      if (task == null || live.isTicked(task.id) || !live.isStarted(task.id)) {
        _stopping.add(t.id);
        timers.stop(t.id);
        continue;
      }
      final held = t.endsAt;
      if (held == null || _extending.contains(t.id)) continue;
      final end = live.endOf(task, day.day);
      if (held.isAtSameMomentAs(end)) continue;
      _retimed[t.id] = end;
      timers.retime(t.id, end);
    }

    final timeline = FeastTimeline.of(day.setup, day.plan);
    for (final t in feastTimersRunning(kitchen)) {
      if (_stopped.contains(t.id)) continue;
      final end = feastEndOf(t, day.plan);
      timers.startFeast(
        feast: CookTimerFeast(
          feastId: feastId,
          taskId: t.id,
          label: end.said,
          letter: timeline.letterOf(t.dish),
          does: feastEndDoes(end),
        ),
        recipeId: t.dish,
        dishTitle: timeline.dishTitle(t.dish),
        total: Duration(minutes: t.minutes),
        left: live.endOf(t, day.day).difference(now),
      );
    }

    // On arming, a step due this very minute still prompts, and so it does
    // when the clock has been set back.
    final minute = kitchen.now;
    final last = _last;
    final from = last == null || last > minute ? minute - 1 : last;
    for (final s in feastStepsStarting(kitchen, from: from, to: minute)) {
      if (!_prompted.add('${s.id}@${s.at}')) continue;
      final words = feastStartByWords(timeline, s);
      timers.prompt(
        key: feastStartKey(feastId, s.task.id),
        title: words.title,
        body: words.body,
        does: words.does,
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
      final tap = read == null
          ? null
          : feastEndTap(read.day, f.taskId, read.now);
      if (read == null || tap == null) continue;
      _stopped.add(f.taskId);
      final crashes = ref.read(crashSinkProvider);
      unawaited(
        ref
            .read(feastRepositoryProvider)
            .tap(feastId, tap, at: read.now)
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
    final task = read?.day.plan.taskById(f.taskId);
    if (read == null || task == null || read.day.live.isTicked(task.id)) return;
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
          .extend(
            feastId,
            task.id,
            minutes: minutes,
            at: read.now,
            move: read.kitchen.extending(task, minutes),
          )
          .then<void>((_) {})
          .catchError((Object error, StackTrace stack) {
            debugPrint('feast: a timer’s minute was not kept: $error');
            crashes.note(error, stack);
          }),
    );
  }
}
