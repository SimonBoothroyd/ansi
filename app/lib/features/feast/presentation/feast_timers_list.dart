/// The feast's Timers: what the kitchen has started, soonest to end first,
/// each with when it comes out and the time left, by its dish's dot. A timer
/// with no place on the stove (cooling, resting, standing) has an hourglass
/// instead of a dot, and no lane. A tap goes to the step that ends it:
/// nothing here starts or stops a timer.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../push/presentation/ring_here.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';
import '../domain/feast_now.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_steps.dart';
import '../domain/feast_timeline.dart';
import 'feast_dish_palette.dart';

/// The wall clock as minutes since [day]'s midnight, or null when [day] is
/// not today. Moves every [every] while it is today.
int? useFeastMinute(WidgetRef ref, DateTime day, {required Duration every}) {
  final at = useFeastClock(ref, day, every: every);
  return at == null ? null : at.hour * 60 + at.minute;
}

/// The wall clock on [day], or null when [day] is not today. Moves every
/// [every] while it is today.
DateTime? useFeastClock(
  WidgetRef ref,
  DateTime day, {
  required Duration every,
}) {
  final clock = ref.watch(clockProvider);
  final tick = useState(0);
  final now = clock();
  final today =
      now.year == day.year && now.month == day.month && now.day == day.day;
  useEffect(() {
    if (!today) return null;
    final timer = Timer.periodic(every, (_) => tick.value++);
    return timer.cancel;
  }, [today, every]);
  return today ? now : null;
}

/// The list itself: what is in, or a line saying nothing is.
class FeastTimersList extends HookConsumerWidget {
  const FeastTimersList({
    required this.timeline,
    required this.day,
    this.onStep,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastDay day;

  /// Goes to the step with this id.
  final void Function(String stepId)? onStep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = useFeastClock(ref, day.day, every: const Duration(seconds: 1));
    final running = feastRunning(day, at);
    if (running.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          feastNothingInLine(timeline, day, at),
          key: const ValueKey('feast-timers-none'),
          style: ansiSans(size: 13, color: AnsiColors.muted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in running)
          _Row(
            key: ValueKey('feast-timer-${t.id}'),
            timeline: timeline,
            task: t,
            words: feastEndShort(t, day.plan),
            left: day.live.endOf(t, day.day).difference(at!),
            onTap: switch (onStep) {
              null => null,
              final go => () => go(feastEndOf(t, day.plan).id),
            },
          ),
      ],
    );
  }
}

/// The timers running at [at]; none when it is null (any day but the
/// feast's).
List<FeastTask> feastRunning(FeastDay day, DateTime? at) =>
    at == null ? const [] : feastTimersRunning(day.at(at));

/// What the Timers say with none running.
String feastNothingInLine(FeastTimeline timeline, FeastDay day, DateTime? at) =>
    switch (timeline.firstHeat) {
      final heat? when day.live.starts.isEmpty =>
        'Nothing cooking yet. First pan on at ${formatClock(heat)}.',
      _ => 'Nothing’s in.',
    };

/// `TIMERS · 3`, the count being those running.
class FeastTimersHeading extends HookConsumerWidget {
  const FeastTimersHeading({required this.day, super.key});

  final FeastDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = useFeastClock(ref, day.day, every: const Duration(seconds: 30));
    final running = feastRunning(day, at).length;
    return Text(
      running == 0 ? 'TIMERS' : 'TIMERS · $running',
      style: ansiMono(size: 10, color: AnsiColors.muted, letterSpacing: 1.4),
    );
  }
}

/// How far a timer is through, as a thin bar.
class FeastTimerBar extends StatelessWidget {
  const FeastTimerBar({
    required this.share,
    required this.fill,
    required this.track,
    super.key,
  });

  final double share;
  final Color fill;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    // The track takes the row's width and the fill is positioned on it: a
    // bare fill in a Stack gets loose constraints and paints nothing.
    child: SizedBox(
      key: const ValueKey('feast-timer-track'),
      height: 4,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: track)),
          Positioned.fill(
            child: FractionallySizedBox(
              key: const ValueKey('feast-timer-fill'),
              alignment: Alignment.centerLeft,
              widthFactor: share.clamp(0.0, 1.0),
              child: ColoredBox(color: fill),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.timeline,
    required this.task,
    required this.words,
    required this.left,
    this.onTap,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastTask task;
  final String words;
  final Duration left;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = timeline.lookOf(task.dish);
    final hue = feastHueOf(look);
    final whole = Duration(minutes: task.minutes).inSeconds;
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 12,
            child: Center(
              child: task.station != null
                  ? FeastDishDot(look: look)
                  : Icon(FLucideIcons.hourglass, size: 12, color: hue.onTint),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(words, style: ansiSans(size: 14, weight: FontWeight.w600)),
                const SizedBox(height: 5),
                FeastTimerBar(
                  share: whole == 0 ? 1 : 1 - left.inSeconds / whole,
                  fill: hue.solid,
                  track: hue.tint,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                feastLeftSaid(left),
                style: ansiMono(size: 15, weight: FontWeight.w500),
              ),
              Text(
                'at ${formatClock(task.end)}',
                style: ansiMono(size: 11, color: AnsiColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
    final tap = onTap;
    return tap == null
        ? row
        : FTappable(behavior: HitTestBehavior.opaque, onPress: tap, child: row);
  }
}

/// `13 min`, or that it is over.
String feastLeftSaid(Duration left) =>
    left <= Duration.zero ? 'time’s up' : formatTimeLeft(left);

/// The phone's Timers, from the foot of the page, with the dish key under
/// them. A tap on one closes the sheet and goes to its step.
Future<void> showFeastTimersSheet(
  BuildContext context, {
  required FeastTimeline timeline,
  required FeastDay day,
  void Function(String stepId)? onStep,
}) => showAnsiSheet<void>(
  context: context,
  builder: (context) => AnsiSheetShell(
    title: 'Timers',
    centerTitle: false,
    dismiss: AnsiSheetDismiss.close,
    scrollable: true,
    children: [
      FeastTimersList(
        timeline: timeline,
        day: day,
        onStep: onStep == null
            ? null
            : (id) {
                popIfCurrent<void>(context);
                onStep(id);
              },
      ),
      const SizedBox(height: 18),
      // The phone has no side column: its colours and its rails' letters are
      // named here.
      FeastDishKey(timeline: timeline),
      const SizedBox(height: 16),
      // Whether this device rings with Ansi closed (slice 8's push).
      const RingHereRow(),
    ],
  ),
);
