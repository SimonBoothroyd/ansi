/// The feast's Timers: what is running now, with the time left and when it
/// ends, then what is still to come, each by its dish's dot. A timer with no
/// place on the stove (cooling, resting, standing) has an hourglass instead
/// of a dot, and no lane. Read from the plan and the clock: nothing here
/// starts or stops a timer.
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
import '../domain/feast_plan.dart';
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

/// The list itself: the running timers, then those to come. A ticked one
/// is done and gone from it.
class FeastTimersList extends HookConsumerWidget {
  const FeastTimersList({
    required this.timeline,
    required this.day,
    this.ticked = const {},
    super.key,
  });

  final FeastTimeline timeline;

  /// The feast's day, for the clock.
  final DateTime day;

  /// The tasks ticked off.
  final Set<String> ticked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = useFeastClock(ref, day, every: const Duration(seconds: 1));
    final now = at == null ? null : at.hour * 60 + at.minute;
    final running = feastRunning(timeline, now, ticked);
    final coming = [
      for (final t in timeline.comingAfter(now))
        if (!ticked.contains(t.id)) t,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in running)
          _Row(
            key: ValueKey('feast-timer-${t.id}'),
            timeline: timeline,
            task: t,
            left: _left(at!, t),
            progress: (now! - t.start) / (t.minutes == 0 ? 1 : t.minutes),
          ),
        for (final t in coming)
          _Row(
            key: ValueKey('feast-timer-${t.id}'),
            timeline: timeline,
            task: t,
          ),
      ],
    );
  }

  /// `4 min`: the time to the task's end ([formatTimeLeft]).
  static String _left(DateTime at, FeastTask t) => feastTimeLeft(at, t);
}

/// The timers running at [now] and not ticked, soonest done first; none
/// when [now] is null (any day but the feast's).
List<FeastTask> feastRunning(
  FeastTimeline timeline,
  int? now,
  Set<String> ticked,
) => now == null
    ? const []
    : [
        for (final t in timeline.runningAt(now))
          if (!ticked.contains(t.id)) t,
      ];

/// The time from [at] to [t]'s end, as a span ([formatTimeLeft]): it sits
/// beside clock times, so it must never read as one.
String feastTimeLeft(DateTime at, FeastTask t) => formatTimeLeft(
  DateTime(
    at.year,
    at.month,
    at.day,
  ).add(Duration(minutes: t.end)).difference(at),
);

/// `TIMERS · 3`, the count being those running.
class FeastTimersHeading extends HookConsumerWidget {
  const FeastTimersHeading({
    required this.timeline,
    required this.day,
    this.ticked = const {},
    super.key,
  });

  final FeastTimeline timeline;
  final DateTime day;
  final Set<String> ticked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = useFeastMinute(ref, day, every: const Duration(seconds: 30));
    final running = feastRunning(timeline, now, ticked).length;
    return Text(
      running == 0 ? 'TIMERS' : 'TIMERS · $running',
      style: ansiMono(size: 10, color: AnsiColors.muted, letterSpacing: 1.4),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.timeline,
    required this.task,
    this.left,
    this.progress,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastTask task;

  /// The time left, while it runs.
  final String? left;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final look = timeline.lookOf(task.dish);
    final hue = feastHueOf(look);
    final idle = left == null;
    final stove = task.station != null;
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 12,
            child: Center(
              child: stove
                  ? FeastDishDot(look: look)
                  : Icon(FLucideIcons.hourglass, size: 12, color: hue.onTint),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ansiSans(size: 12.5, weight: FontWeight.w600),
                ),
                if (progress case final p?)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      // The track takes the row's width and the fill is
                      // positioned on it: a bare fill in a Stack gets loose
                      // constraints and paints nothing.
                      child: SizedBox(
                        key: const ValueKey('feast-timer-track'),
                        height: 4,
                        width: double.infinity,
                        child: Stack(
                          children: [
                            Positioned.fill(child: ColoredBox(color: hue.tint)),
                            Positioned.fill(
                              child: FractionallySizedBox(
                                key: const ValueKey('feast-timer-fill'),
                                alignment: Alignment.centerLeft,
                                widthFactor: p.clamp(0.0, 1.0),
                                child: ColoredBox(color: hue.solid),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                left ?? formatClock(task.start),
                style: ansiMono(size: idle ? 12 : 14, weight: FontWeight.w500),
              ),
              if (!idle)
                Text(
                  'till ${formatClock(task.end)}',
                  style: ansiMono(size: 9.5, color: AnsiColors.muted),
                )
              else if (!stove)
                Text(
                  '${task.minutes} min',
                  style: ansiMono(size: 9.5, color: AnsiColors.muted),
                ),
            ],
          ),
        ],
      ),
    );
    return idle ? Opacity(opacity: 0.6, child: row) : row;
  }
}

/// The phone's Timers, from the foot of the lane, with the dish key under
/// them.
Future<void> showFeastTimersSheet(
  BuildContext context, {
  required FeastTimeline timeline,
  required DateTime day,
  Set<String> ticked = const {},
}) => showAnsiSheet<void>(
  context: context,
  builder: (context) => AnsiSheetShell(
    title: 'Timers',
    centerTitle: false,
    dismiss: AnsiSheetDismiss.close,
    scrollable: true,
    children: [
      FeastTimersList(timeline: timeline, day: day, ticked: ticked),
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
