/// The timeline's drawing: time down the page, a lane per oven place and hob
/// ring and then a lane per dish on the wide screen ([FeastWideCanvas]), the
/// whole plan in one column with the kitchen's timers as thin bars beside it
/// on the phone ([FeastPhoneCanvas]). Nobody is named and no lane is a cook's:
/// whoever is free takes the next job.
///
/// Hands-on jobs are solid blocks in the dish's colour; two at once sit side
/// by side. Something on a recipe timer is a tinted bar that fills up to now
/// and ends in a bell and its time; something warming with no timer is
/// dashed. Time when no job needs hands is hatched, across every dish's lane,
/// and says how long it is. A dashed line with a pill marks a change of oven
/// temperature, a gold rule the serving time, a green one now: drawn under
/// the blocks, so it never runs through their words. A block too narrow for
/// words carries the dish's letter alone ([_WordsOrLetter]); the words read
/// in the Timers and on the phone. No word is ever broken across two lines
/// ([FeastWordSafeText]).
/// Everything is a positioned box in one [Stack] per lane, so a plan of
/// sixty tasks is sixty boxes and no layout pass over the rest.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/dashed_border_box.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_timeline.dart';
import 'feast_dish_palette.dart';

/// How a form of the timeline maps minutes to pixels and sizes its words.
enum FeastTimelineScale {
  /// The tablet's: ten minutes to 64 px.
  wide(perMinute: 6.4, ticks: 42, top: 26, shortest: 11, label: 11),

  /// The phone's: ten minutes to 90 px.
  phone(perMinute: 9, ticks: 38, top: 12, shortest: 15, label: 12.5);

  const FeastTimelineScale({
    required this.perMinute,
    required this.ticks,
    required this.top,
    required this.shortest,
    required this.label,
  });

  final double perMinute;

  /// The width of the clock column on the left.
  final double ticks;

  /// Room above the first ten-minute line for its label and the oven's pill.
  final double top;

  /// The least height a block is drawn at, so a two-minute job still reads.
  final double shortest;

  /// A block's label size.
  final double label;

  static const _bottom = 18.0;

  double y(FeastTimeline timeline, int minute) =>
      top + (minute - timeline.start) * perMinute;

  double height(FeastTimeline timeline) => y(timeline, timeline.end) + _bottom;

  double blockHeight(int minutes) {
    final h = minutes * perMinute - 2;
    return h < shortest ? shortest : h;
  }
}

/// Lane weights on the wide screen, as the board draws them.
const _ovenLane = 48;

/// The least an oven's places take together, so its head and the pill at a
/// change of temperature read in full beside a single sheet place.
const _ovenLeast = 150;
const _ringLane = 34;
const _dishLane = 80;

/// The least width, inside a block's padding, that its words are drawn in;
/// a narrower block shows the dish's letter. A dish lane narrows to it at
/// about eight dishes, an oven place once the dishes take the room.
const _wordsLeast = 54.0;
const _laneGap = 4.0;
const _groupGap = 14.0;
const _strip = 14.0;
const _stripGap = 6.0;

const _stripAmber = Color(0xFFE9B04A);
const _stripInk = Color(0xFF3D2A00);
const _heatLine = Color(0xFFC98A1C);
const _serveInk = Color(0xFFB8860B);
const _hatchDark = AnsiColors.herbSoft;
const _hatchLight = Color(0xFFF5F9F4);

/// What the drawing needs besides the plan: the clock and the clashes.
@immutable
class FeastTimelineMarks {
  const FeastTimelineMarks({this.now, this.clashes = const {}});

  /// Minutes since the feast day's midnight, or null when the feast is not
  /// today: then nothing is faded and no timer fills.
  final int? now;

  /// The tasks a kept clash names, outlined in amber.
  final Set<String> clashes;

  bool isPast(FeastTask t) => now != null && t.end <= now!;

  /// How far a running task is through, or null when it is not running.
  double? progress(FeastTask t) {
    final at = now;
    if (at == null || t.minutes == 0 || at < t.start || at >= t.end) {
      return null;
    }
    return (at - t.start) / t.minutes;
  }
}

/// One column of lanes on the wide screen: an oven's places, the hob's
/// rings, or the dishes' hands-on jobs.
sealed class _Group {
  const _Group();

  int get flex;
}

final class _OvenGroup extends _Group {
  const _OvenGroup(this.use, this.number);

  final FeastOvenUse use;

  /// Counted from 1 when the kitchen has more than one oven, else null.
  final int? number;

  @override
  int get flex =>
      math.max(_ovenLane * use.places.length, _ovenLeast) +
      (_strip + _stripGap).round();
}

final class _HobGroup extends _Group {
  const _HobGroup(this.rings);

  final List<int> rings;

  @override
  int get flex => _ringLane * rings.length;
}

final class _DishGroup extends _Group {
  const _DishGroup(this.dishes);

  final List<String> dishes;

  @override
  int get flex => _dishLane * dishes.length;
}

List<_Group> _groups(FeastTimeline timeline) {
  final several = timeline.setup.kitchen.ovens.length > 1;
  return [
    for (final use in timeline.ovens)
      _OvenGroup(
        use,
        several
            ? timeline.setup.kitchen.ovens.indexWhere(
                    (o) => o.id == use.oven.id,
                  ) +
                  1
            : null,
      ),
    if (timeline.rings.isNotEmpty) _HobGroup(timeline.rings),
    if (timeline.handDishes.isNotEmpty) _DishGroup(timeline.handDishes),
  ];
}

/// Lays [groups] out across the width, after the clock column.
Widget _acrossGroups(
  double ticks,
  List<_Group> groups,
  Widget Function(_Group group) build,
) => Row(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    SizedBox(width: ticks),
    for (final (i, g) in groups.indexed) ...[
      if (i > 0) const SizedBox(width: _groupGap),
      Expanded(flex: g.flex, child: build(g)),
    ],
  ],
);

/// Lays one group's lanes out side by side, [_laneGap] apart.
Widget _acrossLanes<T>(List<T> lanes, Widget Function(T lane) build) => Row(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, lane) in lanes.indexed) ...[
      if (i > 0) const SizedBox(width: _laneGap),
      Expanded(child: build(lane)),
    ],
  ],
);

/// The heads over the wide screen's lanes: OVEN and what it holds, HOB and
/// the rings used, and each dish's letter and name.
class FeastWideHeads extends StatelessWidget {
  const FeastWideHeads({
    required this.timeline,
    required this.ovenNotes,
    super.key,
  });

  final FeastTimeline timeline;

  /// What each oven holds, by its id (`2 shelves, 2 sheets each`).
  final Map<String, String> ovenNotes;

  @override
  Widget build(BuildContext context) {
    final groups = _groups(timeline);
    return SizedBox(
      height: 44,
      child: _acrossGroups(
        FeastTimelineScale.wide.ticks,
        groups,
        (g) => switch (g) {
          _OvenGroup(:final use, :final number) => Row(
            children: [
              const SizedBox(width: _strip + _stripGap),
              Expanded(
                child: _Head(
                  title: number == null ? 'OVEN' : 'OVEN $number',
                  note: ovenNotes[use.oven.id],
                ),
              ),
            ],
          ),
          _HobGroup(:final rings) => _Head(
            title: 'HOB',
            note:
                '${rings.length == 1 ? 'ring' : 'rings'} ${rings.join(' · ')}',
          ),
          _DishGroup(:final dishes) => _acrossLanes(
            dishes,
            (id) => Column(
              key: ValueKey('feast-head-dish-$id'),
              children: [
                _LetterBadge(
                  letter: timeline.letterOf(id),
                  hue: feastHueOf(timeline.lookOf(id)),
                  size: 18,
                ),
                const SizedBox(height: 3),
                Text(
                  timeline.dishTitle(id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: ansiSans(size: 10, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
        },
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.title, this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        title,
        maxLines: 1,
        style: ansiMono(size: 10, weight: FontWeight.w500, letterSpacing: 1.4),
      ),
      if (note case final n?)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: FeastWordSafeText(
            n,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: ansiSans(size: 10, color: AnsiColors.muted, height: 1.2),
          ),
        ),
    ],
  );
}

/// Frame A's drawing: every lane the plan uses, side by side.
class FeastWideCanvas extends StatelessWidget {
  const FeastWideCanvas({
    required this.timeline,
    required this.marks,
    this.nowKey,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastTimelineMarks marks;

  /// Put on the now line, for the page to scroll it into view.
  final Key? nowKey;

  static const _scale = FeastTimelineScale.wide;

  @override
  Widget build(BuildContext context) {
    final groups = _groups(timeline);
    return _Canvas(
      timeline: timeline,
      marks: marks,
      scale: _scale,
      nowKey: nowKey,
      overlays: [
        Positioned(
          left: _scale.ticks,
          right: 0,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: _acrossGroups(
              0,
              groups,
              (g) => g is _OvenGroup
                  ? _OvenPills(timeline: timeline, use: g.use)
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
      lanes: _acrossGroups(
        0,
        groups,
        (g) => switch (g) {
          _OvenGroup(:final use) => _OvenColumn(
            timeline: timeline,
            use: use,
            marks: marks,
          ),
          _HobGroup(:final rings) => _acrossLanes(
            rings,
            (ring) => _Lane(
              key: ValueKey('feast-lane-ring-$ring'),
              timeline: timeline,
              scale: _scale,
              now: marks.now,
              children: [
                for (final t in timeline.ringTasks(ring))
                  _placed(
                    timeline,
                    _scale,
                    t,
                    _StationBlock(
                      task: t,
                      look: timeline.lookOf(t.dish),
                      letter: timeline.letterOf(t.dish),
                      scale: _scale,
                      marks: marks,
                    ),
                  ),
              ],
            ),
          ),
          _DishGroup(:final dishes) => _DishLanes(
            timeline: timeline,
            dishes: dishes,
            marks: marks,
          ),
        },
      ),
    );
  }
}

/// A lane per dish for its hands-on jobs, in the dish's colour, two of one
/// dish at once side by side; and across them all, the hatched time when no
/// dish needs hands.
class _DishLanes extends StatelessWidget {
  const _DishLanes({
    required this.timeline,
    required this.dishes,
    required this.marks,
  });

  final FeastTimeline timeline;
  final List<String> dishes;
  final FeastTimelineMarks marks;

  static const _scale = FeastTimelineScale.wide;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: _acrossLanes(
          dishes,
          (_) => _Lane(
            timeline: timeline,
            scale: _scale,
            now: marks.now,
            children: const [],
          ),
        ),
      ),
      ..._freeBands(timeline, _scale, marks),
      Positioned.fill(
        child: _acrossLanes(
          dishes,
          (id) => Stack(
            key: ValueKey('feast-lane-dish-$id'),
            clipBehavior: Clip.none,
            children: [
              for (final t in timeline.dishHands(id))
                _placed(
                  timeline,
                  _scale,
                  t,
                  _HandsBlock(
                    task: t,
                    look: timeline.lookOf(t.dish),
                    letter: timeline.letterOf(t.dish),
                    scale: _scale,
                    marks: marks,
                    timeUnder: true,
                  ),
                  side: timeline.sideInDish(t),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// An oven's places, its temperature strip beside them, and its changes.
class _OvenColumn extends StatelessWidget {
  const _OvenColumn({
    required this.timeline,
    required this.use,
    required this.marks,
  });

  final FeastTimeline timeline;
  final FeastOvenUse use;
  final FeastTimelineMarks marks;

  static const _scale = FeastTimelineScale.wide;

  @override
  Widget build(BuildContext context) {
    final oven = use.oven.id;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: _strip + _stripGap,
          child: _acrossLanes(
            use.places,
            (place) => _Lane(
              key: ValueKey('feast-lane-oven-$oven-$place'),
              timeline: timeline,
              scale: _scale,
              now: marks.now,
              children: [
                for (final t in timeline.ovenTasks(oven, place))
                  _placed(
                    timeline,
                    _scale,
                    t,
                    _StationBlock(
                      task: t,
                      look: timeline.lookOf(t.dish),
                      letter: timeline.letterOf(t.dish),
                      scale: _scale,
                      marks: marks,
                    ),
                  ),
              ],
            ),
          ),
        ),
        for (final span in use.spans) ...[
          Positioned(
            left: 0,
            width: _strip,
            top: _scale.y(timeline, span.start),
            height: (span.end - span.start) * _scale.perMinute,
            child: _TempStrip(span: span),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: _scale.y(timeline, span.start) - 1,
            height: 2,
            child: const CustomPaint(painter: _DashPainter(_heatLine, 2)),
          ),
        ],
      ],
    );
  }
}

/// The pills at an oven's changes of temperature, laid over every lane so
/// none paints over one, and free to run past a narrow oven's edge.
class _OvenPills extends StatelessWidget {
  const _OvenPills({required this.timeline, required this.use});

  final FeastTimeline timeline;
  final FeastOvenUse use;

  static const _scale = FeastTimelineScale.wide;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final span in use.spans)
        Positioned(
          key: ValueKey('feast-oven-pill-${use.oven.id}-${span.start}'),
          left: 0,
          top: _scale.y(timeline, span.start) - 21,
          child: _Pill(
            text: '${formatClock(span.start)} · ${_change(span)}',
            fill: _stripAmber,
            ink: _stripInk,
          ),
        ),
    ],
  );

  static String _change(FeastOvenSpan span) => switch (span.fromC) {
    null => 'oven on, ${span.tempC}°C',
    final from when from < span.tempC => 'up to ${span.tempC}°C',
    _ => 'down to ${span.tempC}°C',
  };
}

/// The oven's figure as a strip that turns from amber to red as it goes up.
class _TempStrip extends StatelessWidget {
  const _TempStrip({required this.span});

  final FeastOvenSpan span;

  /// Amber at or below the low figure, red at or above the high one.
  static const _low = 180;
  static const _high = 240;

  @override
  Widget build(BuildContext context) {
    final heat = ((span.tempC - _low) / (_high - _low)).clamp(0.0, 1.0);
    final fill = Color.lerp(_stripAmber, AnsiColors.gone, heat)!;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(7),
      ),
      child: RotatedBox(
        quarterTurns: 1,
        child: Text(
          '${span.tempC}°C',
          maxLines: 1,
          overflow: TextOverflow.clip,
          softWrap: false,
          style: ansiMono(
            size: 10,
            weight: FontWeight.w500,
            color: heat > 0.5 ? AnsiColors.surface : _stripInk,
          ),
        ),
      ),
    );
  }
}

/// Frame C's drawing: every hands-on job in the plan in one column, those at
/// the same time side by side, with every dish's cooking and timers as thin
/// bars beside it.
class FeastPhoneCanvas extends StatelessWidget {
  const FeastPhoneCanvas({
    required this.timeline,
    required this.marks,
    this.nowKey,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastTimelineMarks marks;
  final Key? nowKey;

  static const _scale = FeastTimelineScale.phone;

  @override
  Widget build(BuildContext context) {
    final rail = feastRailWidth(timeline.railDishes.length);
    final heat = timeline.firstHeat;
    return _Canvas(
      timeline: timeline,
      marks: marks,
      scale: _scale,
      nowKey: nowKey,
      lanes: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: 6),
          Expanded(
            child: Stack(
              key: const ValueKey('feast-lane-hands'),
              clipBehavior: Clip.none,
              children: [
                ..._freeBands(timeline, _scale, marks),
                for (final t in timeline.hands)
                  if (timeline.sideInAll(t) case final side)
                    _placed(
                      timeline,
                      _scale,
                      t,
                      _HandsBlock(
                        task: t,
                        look: timeline.lookOf(t.dish),
                        letter: timeline.letterOf(t.dish),
                        scale: _scale,
                        marks: marks,
                        showTime: side.of == 1,
                      ),
                      side: side,
                    ),
              ],
            ),
          ),
          for (final dish in timeline.railDishes) ...[
            SizedBox(width: rail.gap),
            SizedBox(
              width: rail.width,
              child: Stack(
                key: ValueKey('feast-rail-$dish'),
                clipBehavior: Clip.none,
                children: [
                  for (final t in timeline.rails(dish))
                    ..._railOf(t, rail.width),
                ],
              ),
            ),
          ],
        ],
      ),
      overlays: [
        if (heat != null) ...[
          Positioned(
            left: _scale.ticks + 6,
            right: 0,
            top: _scale.y(timeline, heat) - 1,
            height: 2,
            child: const CustomPaint(painter: _DashPainter(_heatLine, 2)),
          ),
          Positioned(
            left: _scale.ticks + 60,
            top: _scale.y(timeline, heat) - 9,
            child: _Pill(
              text: '${formatClock(heat)} · first pan on',
              fill: _stripAmber,
              ink: _stripInk,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _railOf(FeastTask t, double width) {
    final hue = feastHueOf(timeline.lookOf(t.dish));
    final look = timeline.lookOf(t.dish);
    final top = _scale.y(timeline, t.start);
    final height = _scale.blockHeight(t.minutes);
    final progress = marks.progress(t);
    return [
      Positioned(
        top: top,
        height: height,
        left: 0,
        right: 0,
        child: Opacity(
          opacity: marks.isPast(t) ? 0.42 : 1,
          child: Container(
            decoration: BoxDecoration(
              color: hue.tint,
              border: Border.all(color: hue.ink, width: 1.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: FeastPatternPainter(
                        look.pattern,
                        hue.patternOnTint,
                      ),
                    ),
                  ),
                  if (progress != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: height * progress,
                      child: ColoredBox(
                        color: hue.solid.withValues(alpha: 0.55),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: top + height - 9,
        left: (width - 17) / 2,
        child: Opacity(
          opacity: marks.isPast(t) ? 0.42 : 1,
          child: Container(
            width: 17,
            height: 17,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: hue.solid, shape: BoxShape.circle),
            child: Icon(FLucideIcons.bell, size: 9, color: hue.onSolid),
          ),
        ),
      ),
    ];
  }
}

/// How wide each of the phone's thin bars is, and the gap before it: the
/// board's eleven pixels, narrower once there are more dishes than fit.
({double width, double gap}) feastRailWidth(int dishes) =>
    dishes <= 8 ? (width: 11, gap: 4) : (width: 7, gap: 2);

/// The letters over the phone's thin bars, one per dish, in the bars' order.
class FeastRailHeads extends StatelessWidget {
  const FeastRailHeads({required this.timeline, super.key});

  final FeastTimeline timeline;

  @override
  Widget build(BuildContext context) {
    final rail = feastRailWidth(timeline.railDishes.length);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final dish in timeline.railDishes) ...[
          SizedBox(width: rail.gap),
          SizedBox(
            width: rail.width,
            height: 12,
            child: OverflowBox(
              maxWidth: 24,
              child: Text(
                timeline.letterOf(dish),
                textAlign: TextAlign.center,
                maxLines: 1,
                style: ansiMono(
                  size: 9,
                  weight: FontWeight.w600,
                  color: feastHueOf(timeline.lookOf(dish)).onTint,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The ground every form shares: the clock down the left, the ten-minute
/// lines, the lanes, the serving rule and the now line.
class _Canvas extends StatelessWidget {
  const _Canvas({
    required this.timeline,
    required this.marks,
    required this.scale,
    required this.lanes,
    this.overlays = const [],
    this.nowKey,
  });

  final FeastTimeline timeline;
  final FeastTimelineMarks marks;
  final FeastTimelineScale scale;
  final Widget lanes;
  final List<Widget> overlays;
  final Key? nowKey;

  @override
  Widget build(BuildContext context) {
    final now = marks.now;
    final showNow = now != null && now >= timeline.start && now <= timeline.end;
    final serve = scale.y(timeline, timeline.serveAt);
    final nowY = showNow ? scale.y(timeline, now) : null;
    return RepaintBoundary(
      child: SizedBox(
        height: scale.height(timeline),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _GridPainter(timeline, scale)),
            ),
            for (var m = timeline.start; m <= timeline.end; m += 10)
              // The serving rule says its own time, and the now pill says
              // its own over the tick it would cover.
              if (m != timeline.serveAt &&
                  !(nowY != null &&
                      (scale.y(timeline, m) - nowY).abs() < kFeastNowPillClear))
                Positioned(
                  key: ValueKey('feast-tick-${formatClock(m)}'),
                  left: 0,
                  width: scale.ticks - 6,
                  top: scale.y(timeline, m) - 7,
                  child: Text(
                    formatClock(m),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    style: ansiMono(size: 10, color: AnsiColors.muted),
                  ),
                ),
            // Now runs under the lanes: in the gaps between them here, and
            // over each lane's ground in [_Lane], never over a block's words.
            if (nowY != null)
              Positioned(
                left: scale.ticks - 4,
                right: 0,
                top: nowY - 1.25,
                height: 2.5,
                child: ColoredBox(key: nowKey, color: AnsiColors.herb),
              ),
            Positioned(
              left: scale.ticks,
              right: 0,
              top: 0,
              bottom: 0,
              child: lanes,
            ),
            ...overlays,
            Positioned(
              left: 0,
              right: 0,
              top: serve - 10,
              height: 20,
              child: _ServeRule(serveAt: timeline.serveAt),
            ),
            if (nowY != null)
              Positioned(
                key: const ValueKey('feast-now-pill'),
                left: -4,
                top: nowY - 9,
                child: _Pill(
                  text: formatClock(now!),
                  fill: AnsiColors.herb,
                  ink: AnsiColors.surface,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A lane on the wide screen: a white column from the top line to the last,
/// with its blocks on it.
class _Lane extends StatelessWidget {
  const _Lane({
    required this.timeline,
    required this.scale,
    required this.children,
    this.now,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastTimelineScale scale;
  final List<Widget> children;

  /// The now line's minute, drawn on the lane's ground under its blocks.
  final int? now;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: 0,
        right: 0,
        top: scale.y(timeline, timeline.start),
        height: (timeline.end - timeline.start) * scale.perMinute,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AnsiColors.surface,
            border: Border.all(color: AnsiColors.line),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      if (now case final at? when at >= timeline.start && at <= timeline.end)
        Positioned(
          key: const ValueKey('feast-now-under'),
          left: 0,
          right: 0,
          top: scale.y(timeline, at) - 1.25,
          height: 2.5,
          child: const ColoredBox(color: AnsiColors.herb),
        ),
      ...children,
    ],
  );
}

/// [block] at [t]'s time, in column `side.column` of `side.of` across its
/// lane.
Widget _placed(
  FeastTimeline timeline,
  FeastTimelineScale scale,
  FeastTask t,
  Widget block, {
  FeastSide side = (column: 0, of: 1),
}) => Positioned(
  left: 3,
  right: 3,
  top: scale.y(timeline, t.start) + 1,
  height: scale.blockHeight(t.minutes),
  child: side.of == 1
      ? block
      : Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < side.of; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                child: i == side.column ? block : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
);

/// The time no job needs hands, hatched, saying how long: one band across
/// whatever lanes the caller's [Stack] spans.
List<Widget> _freeBands(
  FeastTimeline timeline,
  FeastTimelineScale scale,
  FeastTimelineMarks marks,
) => [
  for (final gap in timeline.freeTime())
    Positioned(
      key: ValueKey('feast-free-${gap.start}'),
      left: 3,
      right: 3,
      top: scale.y(timeline, gap.start) + 1,
      height: gap.minutes * scale.perMinute - 2,
      child: Opacity(
        opacity: marks.now != null && gap.end <= marks.now! ? 0.42 : 1,
        child: _FreeBlock(minutes: gap.minutes),
      ),
    ),
];

/// Lays [child] out at its own height inside the block, and clips whatever
/// does not fit, so a short block never overflows.
Widget _fit(Widget child, {Alignment alignment = Alignment.centerLeft}) =>
    ClipRect(
      child: OverflowBox(
        alignment: alignment,
        minHeight: 0,
        maxHeight: double.infinity,
        child: child,
      ),
    );

int _lines(double height, double size) {
  final n = ((height - 4) / (size * 1.25)).floor();
  return n < 1 ? 1 : n;
}

/// A hands-on job: solid in the dish's colour, its words and its start.
///
/// Beside its words when there is room across ([showTime]); under them in a
/// narrow dish lane ([timeUnder]), once the block is tall enough for both.
/// Too narrow for words, it shows the dish's [letter].
class _HandsBlock extends StatelessWidget {
  const _HandsBlock({
    required this.task,
    required this.look,
    required this.letter,
    required this.scale,
    required this.marks,
    this.timeUnder = false,
    this.showTime = true,
  });

  final FeastTask task;
  final FeastDishLook look;
  final String letter;
  final FeastTimelineScale scale;
  final FeastTimelineMarks marks;
  final bool timeUnder;
  final bool showTime;

  /// The least height that holds a line of words and the time under it.
  static const _underLeast = 30.0;

  @override
  Widget build(BuildContext context) {
    final hue = feastHueOf(look);
    final height = scale.blockHeight(task.minutes);
    final radius = BorderRadius.circular(8);
    final under = timeUnder && showTime && height >= _underLeast;
    Widget words(double room) => _Plate(
      look: look,
      child: FeastWordSafeText(
        task.label,
        maxLines: _lines(room, scale.label),
        style: ansiSans(
          size: scale.label,
          weight: FontWeight.w600,
          color: hue.onSolid,
          height: 1.2,
        ),
      ),
    );
    final time = _Plate(
      look: look,
      child: Text(
        formatClock(task.start),
        maxLines: 1,
        softWrap: false,
        style: ansiMono(
          size: scale.label - 1.5,
          weight: FontWeight.w500,
          color: hue.onSolid,
        ),
      ),
    );
    final Widget content;
    if (under) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [words(height - 14), const SizedBox(height: 2), time],
      );
    } else if (timeUnder || !showTime || height < 18) {
      content = words(height);
    } else {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Align(alignment: Alignment.topLeft, child: words(height)),
          ),
          const SizedBox(width: 4),
          time,
        ],
      );
    }
    return Opacity(
      key: ValueKey('feast-task-${task.id}'),
      opacity: marks.isPast(task) ? 0.42 : 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(color: hue.solid, borderRadius: radius),
            child: ClipRRect(
              borderRadius: radius,
              child: CustomPaint(
                painter: FeastPatternPainter(look.pattern, hue.patternOnSolid),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _fit(
                    _WordsOrLetter(
                      words: content,
                      letter: _Plate(
                        look: look,
                        child: Text(
                          letter,
                          maxLines: 1,
                          softWrap: false,
                          style: ansiMono(
                            size: scale.label - 1.5,
                            weight: FontWeight.w600,
                            color: hue.onSolid,
                          ),
                        ),
                      ),
                    ),
                    alignment: under ? Alignment.topLeft : Alignment.centerLeft,
                  ),
                ),
              ),
            ),
          ),
          if (marks.clashes.contains(task.id)) _ClashOutline(task: task),
        ],
      ),
    );
  }
}

/// The solid behind a hands-on job's words where its pattern would run
/// under them, so they read on the solid alone; nothing on a plain dish.
class _Plate extends StatelessWidget {
  const _Plate({required this.look, required this.child});

  final FeastDishLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) => look.pattern == FeastDishPattern.solid
      ? child
      : DecoratedBox(
          key: const ValueKey('feast-word-plate'),
          decoration: BoxDecoration(
            color: feastHueOf(look).solid,
            borderRadius: BorderRadius.circular(3),
          ),
          child: child,
        );
}

/// Something on an oven place or a hob ring: a tinted bar, solid-edged and
/// ending in a bell when it is on a recipe timer, dashed when it is only
/// warming. It fills up to now while it runs.
class _StationBlock extends StatelessWidget {
  const _StationBlock({
    required this.task,
    required this.look,
    required this.letter,
    required this.scale,
    required this.marks,
  });

  final FeastTask task;
  final FeastDishLook look;
  final FeastTimelineScale scale;
  final FeastTimelineMarks marks;

  /// The dish's letter, drawn in a badge in place of the words when the
  /// place's lane is too narrow to say them: a hob ring's always, an oven
  /// place's once the dishes take the room.
  final String letter;

  @override
  Widget build(BuildContext context) {
    final hue = feastHueOf(look);
    final timed = task.timer != null;
    final height = scale.blockHeight(task.minutes);
    final progress = marks.progress(task);
    final bell = timed && height >= 34;
    final radius = BorderRadius.circular(8);
    final body = ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: FeastPatternPainter(look.pattern, hue.patternOnTint),
            ),
          ),
          if (progress != null)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: height * progress,
              child: ColoredBox(
                color: hue.solid.withValues(alpha: FeastHue.runningAlpha),
              ),
            ),
          Positioned.fill(
            bottom: bell ? 16 : 0,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 3, 4, 0),
              child: _fit(
                _WordsOrLetter(
                  words: FeastWordSafeText(
                    task.label,
                    maxLines: _lines(height - (bell ? 16 : 0), 10),
                    style: ansiSans(
                      size: 10,
                      weight: FontWeight.w600,
                      color: hue.onTint,
                      height: 1.15,
                    ),
                  ),
                  letter: _LetterBadge(letter: letter, hue: hue),
                ),
                alignment: Alignment.topLeft,
              ),
            ),
          ),
          if (bell)
            Positioned(
              left: 5,
              right: 4,
              bottom: 3,
              // Shrunk rather than cut in a narrow ring's lane: the end time
              // is the point of the bell.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(FLucideIcons.bell, size: 10, color: hue.onTint),
                    const SizedBox(width: 3),
                    Text(
                      formatClock(task.end),
                      maxLines: 1,
                      softWrap: false,
                      style: ansiMono(
                        size: 9.5,
                        weight: FontWeight.w500,
                        color: hue.onTint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    return Opacity(
      key: ValueKey('feast-station-${task.id}'),
      opacity: marks.isPast(task) ? 0.42 : 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: hue.tint,
              borderRadius: radius,
              border: timed ? Border.all(color: hue.ink, width: 1.5) : null,
            ),
            child: timed
                ? body
                : DashedBorderBox(
                    color: hue.ink,
                    radius: 8,
                    padding: EdgeInsets.zero,
                    child: body,
                  ),
          ),
          if (marks.clashes.contains(task.id)) _ClashOutline(task: task),
        ],
      ),
    );
  }
}

/// The amber edge on a task a kept clash names.
class _ClashOutline extends StatelessWidget {
  const _ClashOutline({required this.task});

  final FeastTask task;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      key: ValueKey('feast-clash-${task.id}'),
      decoration: BoxDecoration(
        border: Border.all(color: AnsiColors.aging, width: 2.5),
        borderRadius: BorderRadius.circular(8),
      ),
    ),
  );
}

/// Time no job needs hands: hatched, saying how long.
class _FreeBlock extends StatelessWidget {
  const _FreeBlock({required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: CustomPaint(
      painter: const _HatchPainter(),
      child: _fit(
        Center(
          child: Text(
            minutes >= 10 ? '$minutes min free' : '$minutes min',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ansiSerif(
              size: AnsiType.small,
              color: AnsiColors.herbDeep,
              weight: FontWeight.w400,
            ).copyWith(fontStyle: FontStyle.italic),
          ),
        ),
        alignment: Alignment.center,
      ),
    ),
  );
}

/// The gold rule at the serving time.
class _ServeRule extends StatelessWidget {
  const _ServeRule({required this.serveAt});

  final int serveAt;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('feast-serve-rule'),
    children: [
      const Expanded(
        child: SizedBox(height: 2, child: ColoredBox(color: AnsiColors.aging)),
      ),
      const SizedBox(width: 7),
      const Icon(FLucideIcons.utensils, size: 15, color: _serveInk),
      const SizedBox(width: 7),
      // Capped rather than flexible, so the two rules share what is left.
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: Text(
          'On the table · ${formatClock(serveAt)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ansiSerif(size: AnsiType.small),
        ),
      ),
      const SizedBox(width: 7),
      const Icon(FLucideIcons.utensils, size: 15, color: _serveInk),
      const SizedBox(width: 7),
      const Expanded(
        child: SizedBox(height: 2, child: ColoredBox(color: AnsiColors.aging)),
      ),
    ],
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.fill, required this.ink});

  final String text;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(AnsiRadii.pill),
    ),
    child: Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: ansiMono(size: 10, weight: FontWeight.w500, color: ink),
    ),
  );
}

/// The faint dashed ten-minute lines, across everything right of the clock.
class _GridPainter extends CustomPainter {
  const _GridPainter(this.timeline, this.scale);

  final FeastTimeline timeline;
  final FeastTimelineScale scale;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AnsiColors.ink.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    for (var m = timeline.start; m <= timeline.end; m += 10) {
      final y = scale.y(timeline, m);
      for (var x = scale.ticks; x < size.width; x += 7) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.timeline != timeline || old.scale != scale;
}

/// A horizontal dashed line through the middle of its box.
class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, this.width);

  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color || old.width != width;
}

/// Free time's diagonal hatching.
class _HatchPainter extends CustomPainter {
  const _HatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _hatchLight);
    final paint = Paint()
      ..color = _hatchDark
      ..strokeWidth = 6;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width; x += 17) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HatchPainter old) => false;
}

/// How near a ten-minute tick may sit to the now line before the now pill,
/// drawn over the clock column, hides it.
const kFeastNowPillClear = 16.0;

/// A dish's letter in a small badge, in its solid colour.
class _LetterBadge extends StatelessWidget {
  const _LetterBadge({required this.letter, required this.hue, this.size = 16});

  final String letter;
  final FeastHue hue;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('feast-letter-badge'),
    constraints: BoxConstraints(minWidth: size),
    height: size,
    padding: EdgeInsets.symmetric(horizontal: size / 5),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: hue.solid,
      borderRadius: BorderRadius.circular(size / 2),
    ),
    child: Text(
      letter,
      maxLines: 1,
      softWrap: false,
      style: ansiMono(
        size: size * 0.59,
        weight: FontWeight.w600,
        color: hue.onSolid,
      ),
    ),
  );
}

/// A block's words, or the dish's letter when the block is narrower than
/// [_wordsLeast]: in a narrow lane a word cut to `S…` says less than the
/// letter. Only the one shown is laid out, painted and found.
class _WordsOrLetter extends MultiChildRenderObjectWidget {
  _WordsOrLetter({required Widget words, required Widget letter})
    : super(children: [words, letter]);

  @override
  _RenderWordsOrLetter createRenderObject(BuildContext context) =>
      _RenderWordsOrLetter();
}

class _RenderWordsOrLetter extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WordSafeParent>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WordSafeParent> {
  RenderBox? _shown;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WordSafeParent) {
      child.parentData = _WordSafeParent();
    }
  }

  @override
  void performLayout() {
    final words = firstChild;
    final letter = words == null ? null : childAfter(words);
    if (words == null || letter == null) {
      _shown = null;
      size = constraints.smallest;
      return;
    }
    final roomy =
        !constraints.hasBoundedWidth || constraints.maxWidth >= _wordsLeast;
    final shown = (roomy ? words : letter)
      ..layout(constraints.loosen(), parentUsesSize: true);
    _shown = shown;
    size = constraints.constrain(shown.size);
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _shown?.getDistanceToActualBaseline(baseline);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shown case final shown?) context.paintChild(shown, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _shown?.hitTest(result, position: position) ?? false;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown case final shown?) visitor(shown);
  }
}

/// Words that wrap only between words. When a single word is wider than the
/// room, the text keeps to one line and ends in `…` rather than breaking
/// that word across two lines, as `Softe` / `n the onio` / `n`. Both forms
/// are built and the layout shows the one the width allows
/// ([_RenderWordSafe]); the one-line form is a bare [RichText], so a finder
/// for the words meets them once.
class FeastWordSafeText extends StatelessWidget {
  const FeastWordSafeText(
    this.text, {
    required this.style,
    required this.maxLines,
    this.textAlign = TextAlign.start,
    super.key,
  });

  final String text;
  final TextStyle style;
  final int maxLines;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) => _WordSafe(
    children: [
      Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: style,
      ),
      RichText(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        textScaler: MediaQuery.textScalerOf(context),
      ),
    ],
  );
}

class _WordSafe extends MultiChildRenderObjectWidget {
  const _WordSafe({required super.children});

  @override
  _RenderWordSafe createRenderObject(BuildContext context) => _RenderWordSafe();
}

class _WordSafeParent extends ContainerBoxParentData<RenderBox> {}

/// Two children, the wrapping text and the one line; lays out, paints and
/// hit-tests only the one its width allows: the wrapping one while its
/// widest word fits.
class _RenderWordSafe extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WordSafeParent>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WordSafeParent> {
  RenderBox? _shown;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WordSafeParent) {
      child.parentData = _WordSafeParent();
    }
  }

  @override
  void performLayout() {
    final wrapping = firstChild;
    final oneLine = wrapping == null ? null : childAfter(wrapping);
    if (wrapping == null || oneLine == null) {
      _shown = null;
      size = constraints.smallest;
      return;
    }
    final paragraph = _paragraphIn(wrapping);
    final fits =
        paragraph == null ||
        !constraints.hasBoundedWidth ||
        _widestWord(paragraph) <= constraints.maxWidth;
    final shown = (fits ? wrapping : oneLine)
      ..layout(constraints, parentUsesSize: true);
    _shown = shown;
    size = shown.size;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      firstChild?.getMinIntrinsicWidth(height) ?? 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild?.getMaxIntrinsicWidth(height) ?? 0;

  @override
  double computeMinIntrinsicHeight(double width) =>
      firstChild?.getMinIntrinsicHeight(width) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      firstChild?.getMaxIntrinsicHeight(width) ?? 0;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _shown?.getDistanceToActualBaseline(baseline);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shown case final shown?) context.paintChild(shown, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _shown?.hitTest(result, position: position) ?? false;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown case final shown?) visitor(shown);
  }

  static RenderParagraph? _paragraphIn(RenderObject node) {
    if (node is RenderParagraph) return node;
    RenderParagraph? found;
    node.visitChildren((c) => found ??= _paragraphIn(c));
    return found;
  }

  static double _widestWord(RenderParagraph paragraph) {
    final span = paragraph.text;
    final style = span is TextSpan ? span.style : null;
    var widest = 0.0;
    for (final word in span.toPlainText().split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: paragraph.textDirection,
        textScaler: paragraph.textScaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    return widest;
  }
}
