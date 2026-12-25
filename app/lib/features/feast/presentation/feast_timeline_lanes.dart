/// The timeline's drawing: time down the page, a lane per dish and only
/// dishes on the wide screen ([FeastWideCanvas]), the whole plan in one
/// column with the kitchen's timers as thin bars beside it on the phone
/// ([FeastPhoneCanvas]). Nobody is named and no lane is a cook's: whoever is
/// free takes the next job.
///
/// Everything a dish needs sits in its lane, in its colour. A job for hands
/// is a solid block; something on a recipe timer is a tinted block that
/// fills up to now and ends in a bell and its time; something warming with
/// no timer is dashed. On the wide screen each says where it is in the
/// kitchen's words under its name (`Oven · top shelf`, `Hob · ring 1`); a
/// rest says no place. What cooks keeps its lane's width; a job for hands
/// while it runs sits over its right side, edged in white, and two jobs for
/// hands at once split the lane ([FeastSlot]). The oven has no lane: its
/// figure is a strip beside the clock, and each change a dashed line across
/// every lane with its pill, as is the first pan on. Time when no job needs
/// hands is hatched behind every lane and says how long in the first lane
/// with nothing in it. A gold rule marks the serving time, a green one now;
/// the lines are drawn under the blocks, so none runs through their words.
/// A block too narrow for words carries the dish's letter alone
/// ([_WordsOrLetter]); no word is ever broken across two lines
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
import '../domain/home_kitchen.dart';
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

/// The least width, inside a block's padding, that its words are drawn in;
/// a narrower block shows the dish's letter. Five dish lanes in portrait
/// keep their words, a job over its dish's cooking too; a lane narrows to it
/// at about a dozen dishes.
const _wordsLeast = 44.0;
const _laneGap = 4.0;

/// The ovens' strips, between the clock and the first lane: the room before
/// the first, each strip's width, the room between two, and after the last.
const _stripLead = 4.0;
const _strip = 14.0;
const _stripGap = 4.0;
const _stripTail = 6.0;

const _stripAmber = Color(0xFFE9B04A);
const _stripInk = Color(0xFF3D2A00);
const _heatLine = Color(0xFFC98A1C);
const _serveInk = Color(0xFFB8860B);
const _hatchDark = AnsiColors.herbSoft;
const _hatchLight = Color(0xFFF5F9F4);

/// What the drawing needs besides the plan: the clock, the clashes, the
/// ticks, and what a tap on a job does.
@immutable
class FeastTimelineMarks {
  const FeastTimelineMarks({
    this.now,
    this.clashes = const {},
    this.ticked = const {},
    this.started = const {},
    this.onTap,
  });

  /// Minutes since the feast day's midnight, or null when the feast is not
  /// today: then nothing is faded and no timer fills.
  final int? now;

  /// The tasks a kept clash names, outlined in amber.
  final Set<String> clashes;

  /// The tasks ticked off: ruled through and greyed.
  final Set<String> ticked;

  /// The tasks whose timers the kitchen has started: only those fill.
  final Set<String> started;

  /// Ticks a job for hands off, or undoes its tick, and opens what cooks;
  /// null on any day but the feast's.
  final void Function(FeastTask task)? onTap;

  /// Its time has gone and nobody is waiting for it: what cooks is not past
  /// until someone says it is out.
  bool isPast(FeastTask t) => now != null && t.end <= now! && !t.isHeated;

  bool isTicked(FeastTask t) => ticked.contains(t.id);

  /// A ticked job greyed as a struck step is; one ended, faded.
  double opacityOf(FeastTask t) => isTicked(t)
      ? 0.45
      : isPast(t)
      ? 0.42
      : 1;

  /// [style] ruled through when [t] is ticked.
  TextStyle struck(FeastTask t, TextStyle style) => isTicked(t)
      ? style.copyWith(
          decoration: TextDecoration.lineThrough,
          decorationColor: style.color,
        )
      : style;

  /// [child], the block drawn for [t], answering a tap when the day allows.
  Widget tappable(FeastTask t, Widget child) {
    final tap = onTap;
    if (tap == null) return child;
    return FTappable(
      semanticsLabel: isTicked(t) ? '${t.label}, done' : t.label,
      onPress: () => tap(t),
      child: isTicked(t)
          ? KeyedSubtree(key: ValueKey('feast-ticked-${t.id}'), child: child)
          : child,
    );
  }

  /// How far a running task is through, or null when it is not running. One
  /// on a timer runs from when it was started until it is out.
  double? progress(FeastTask t) {
    final at = now;
    if (at == null || t.minutes == 0 || isTicked(t)) return null;
    if (t.rings) {
      if (!started.contains(t.id)) return null;
      return ((at - t.start) / t.minutes).clamp(0.0, 1.0);
    }
    if (at < t.start || at >= t.end) return null;
    return (at - t.start) / t.minutes;
  }
}

/// Lays one lane per item out side by side, [_laneGap] apart.
Widget _acrossLanes<T>(List<T> lanes, Widget Function(T lane) build) => Row(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, lane) in lanes.indexed) ...[
      if (i > 0) const SizedBox(width: _laneGap),
      Expanded(child: build(lane)),
    ],
  ],
);

/// How much width the ovens' temperature strips take between the clock and
/// the first lane: none for a plan that uses no oven.
double _stripsWidth(int ovens) => ovens == 0
    ? 0
    : _stripLead + ovens * _strip + (ovens - 1) * _stripGap + _stripTail;

/// Where oven [i]'s strip starts, from the clock's edge.
double _stripLeft(int i) => _stripLead + i * (_strip + _stripGap);

/// The heads over the wide screen's lanes: a small *oven* over the
/// temperature strips, then each dish's letter and name.
class FeastWideHeads extends StatelessWidget {
  const FeastWideHeads({required this.timeline, super.key});

  final FeastTimeline timeline;

  @override
  Widget build(BuildContext context) {
    final ovens = timeline.ovens.length;
    final strips = _stripsWidth(ovens);
    return SizedBox(
      height: 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: FeastTimelineScale.wide.ticks),
          if (strips > 0)
            SizedBox(
              key: const ValueKey('feast-head-oven'),
              width: strips,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: _stripLead,
                  right: _stripTail,
                  bottom: 2,
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: OverflowBox(
                    maxWidth: 60,
                    maxHeight: 20,
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      ovens == 1 ? 'oven' : 'ovens',
                      maxLines: 1,
                      softWrap: false,
                      style: ansiSans(size: 10, color: AnsiColors.muted),
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: _acrossLanes(
              timeline.dishes,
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
          ),
        ],
      ),
    );
  }
}

/// Frame A's drawing: a lane per dish, the ovens' strips beside the clock,
/// and the pills at each change of heat over every lane.
class FeastWideCanvas extends StatelessWidget {
  const FeastWideCanvas({
    required this.timeline,
    required this.marks,
    this.kitchen,
    this.nowKey,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastTimelineMarks marks;

  /// The home's kitchen, for an oven place's shelf; null when it is not
  /// known, and then the block names the plan's place.
  final HomeKitchen? kitchen;

  /// Put on the now line, for the page to scroll it into view.
  final Key? nowKey;

  static const _scale = FeastTimelineScale.wide;

  /// How near two pills may sit before they share a row, side by side.
  static const _pillClear = 20.0;

  @override
  Widget build(BuildContext context) {
    final strips = _stripsWidth(timeline.ovens.length);
    final pills = _heatPills(timeline)
      ..sort((a, b) => a.minute.compareTo(b.minute));
    final rows = <List<({int minute, Widget pill})>>[];
    for (final p in pills) {
      if (rows.isNotEmpty &&
          (p.minute - rows.last.first.minute) * _scale.perMinute < _pillClear) {
        rows.last.add(p);
      } else {
        rows.add([p]);
      }
    }
    return _Canvas(
      timeline: timeline,
      marks: marks,
      scale: _scale,
      nowKey: nowKey,
      lanes: _WideLanes(
        timeline: timeline,
        marks: marks,
        kitchen: kitchen,
        strips: strips,
      ),
      overlays: [
        // Over every lane, so none paints over a pill.
        Positioned.fill(
          child: IgnorePointer(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final row in rows)
                  Positioned(
                    left: _scale.ticks + strips - 2,
                    top: _scale.y(timeline, row.first.minute) - 21,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, p) in row.indexed) ...[
                          if (i > 0) const SizedBox(width: 4),
                          p.pill,
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// A pill for each oven's coming on and each change of its figure, and one
  /// for the first pan.
  static List<({int minute, Widget pill})> _heatPills(FeastTimeline timeline) =>
      [
        for (final use in timeline.ovens)
          for (final span in use.spans)
            (
              minute: span.start,
              pill: _Pill(
                key: ValueKey('feast-oven-pill-${use.oven.id}-${span.start}'),
                text: '${formatClock(span.start)} · ${_change(use, span)}',
                fill: _stripAmber,
                ink: _stripInk,
              ),
            ),
        if (timeline.firstHeat case final heat?)
          (
            minute: heat,
            pill: _Pill(
              key: const ValueKey('feast-first-pan'),
              text: '${formatClock(heat)} · first pan on',
              fill: _stripAmber,
              ink: _stripInk,
            ),
          ),
      ];

  static String _change(FeastOvenUse use, FeastOvenSpan span) {
    final oven = use.title.toLowerCase();
    return switch (span.fromC) {
      null => '$oven on, ${span.tempC}°C',
      final from when from < span.tempC =>
        use.number == null
            ? 'up to ${span.tempC}°C'
            : '$oven up to ${span.tempC}°C',
      _ =>
        use.number == null
            ? 'down to ${span.tempC}°C'
            : '$oven down to ${span.tempC}°C',
    };
  }
}

/// The ovens' strips and the dish lanes: each lane's ground, the free time
/// hatched behind them all, the dashed line at each change of heat, then
/// every dish's blocks, drawn in that order so the lines run under the
/// words.
class _WideLanes extends StatelessWidget {
  const _WideLanes({
    required this.timeline,
    required this.marks,
    required this.kitchen,
    required this.strips,
  });

  final FeastTimeline timeline;
  final FeastTimelineMarks marks;
  final HomeKitchen? kitchen;
  final double strips;

  static const _scale = FeastTimelineScale.wide;

  @override
  Widget build(BuildContext context) {
    final freeWords = <String, List<FeastGap>>{};
    for (final gap in timeline.freeTime()) {
      if (timeline.freeLane(gap) case final id?) {
        (freeWords[id] ??= []).add(gap);
      }
    }
    final heat = {
      for (final use in timeline.ovens)
        for (final span in use.spans) span.start,
      ?timeline.firstHeat,
    };
    return Stack(
      key: const ValueKey('feast-lanes'),
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: strips,
          child: _acrossLanes(
            timeline.dishes,
            (_) => _Lane(timeline: timeline, scale: _scale, now: marks.now),
          ),
        ),
        ..._freeBands(timeline, _scale, marks, left: strips + 3, words: false),
        for (final m in heat)
          Positioned(
            key: ValueKey('feast-heat-line-$m'),
            left: 0,
            right: 0,
            top: _scale.y(timeline, m) - 1,
            height: 2,
            child: const CustomPaint(painter: _DashPainter(_heatLine, 2)),
          ),
        for (final (i, use) in timeline.ovens.indexed)
          for (final span in use.spans)
            Positioned(
              key: ValueKey('feast-strip-${use.oven.id}-${span.start}'),
              left: _stripLeft(i),
              width: _strip,
              top: _scale.y(timeline, span.start),
              height: (span.end - span.start) * _scale.perMinute,
              child: _TempStrip(span: span, number: use.number),
            ),
        Positioned.fill(
          left: strips,
          child: _acrossLanes(
            timeline.dishes,
            (id) => _DishLane(
              timeline: timeline,
              dish: id,
              marks: marks,
              kitchen: kitchen,
              freeWords: freeWords[id] ?? const [],
            ),
          ),
        ),
      ],
    );
  }
}

/// One dish's lane: everything the dish has, in its colour, each block where
/// its [FeastSlot] puts it, and the words of any free time it holds.
///
/// A job for hands over its dish's cooking always has room for two lines of
/// words ([feastOverLeast]), so it may look longer than it lasts. Stretched,
/// it grows down from its start; where that would reach the next thing in
/// its part of the lane (another block, free time's words) or the lane's
/// end, it moves up to end just above it, no higher than the thing before;
/// with no room for two lines even then, it keeps the room there is and its
/// words end in `…`.
class _DishLane extends StatelessWidget {
  const _DishLane({
    required this.timeline,
    required this.dish,
    required this.marks,
    required this.kitchen,
    required this.freeWords,
  });

  final FeastTimeline timeline;
  final String dish;
  final FeastTimelineMarks marks;
  final HomeKitchen? kitchen;
  final List<FeastGap> freeWords;

  static const _scale = FeastTimelineScale.wide;

  @override
  Widget build(BuildContext context) {
    final look = timeline.lookOf(dish);
    final letter = timeline.letterOf(dish);
    final tasks = timeline.dishTasks(dish);
    final overs = _overBoxes(tasks);
    // Each block takes its slot's part of the lane's width, a hair from a
    // block beside it.
    Widget slotted(FeastTask t, Widget block) {
      final slot = timeline.slotOf(t);
      final whole = slot.width >= 1;
      final box = overs[t];
      return Positioned(
        left: 3,
        right: 3,
        top: box?.top ?? _scale.y(timeline, t.start) + 1,
        height: box?.height ?? _scale.blockHeight(t.minutes),
        child: Align(
          alignment: whole
              ? Alignment.topLeft
              : FractionalOffset(slot.left / (1 - slot.width), 0),
          child: FractionallySizedBox(
            widthFactor: slot.width,
            heightFactor: 1,
            child: Padding(
              padding: EdgeInsets.only(
                left: slot.left > 0 ? 1 : 0,
                right: slot.left + slot.width < 0.999 ? 1 : 0,
              ),
              child: block,
            ),
          ),
        ),
      );
    }

    return Stack(
      key: ValueKey('feast-lane-dish-$dish'),
      clipBehavior: Clip.none,
      children: [
        for (final gap in freeWords)
          Positioned(
            key: ValueKey('feast-free-words-${gap.start}'),
            left: 3,
            right: 3,
            top: _scale.y(timeline, gap.start) + 1,
            height: gap.minutes * _scale.perMinute - 2,
            child: Opacity(
              opacity: marks.now != null && gap.end <= marks.now! ? 0.42 : 1,
              child: _FreeWords(minutes: gap.minutes),
            ),
          ),
        // What cooks first, so a job for hands over it is drawn on top.
        for (final t in tasks)
          if (t.kind != FeastTaskKind.hands)
            slotted(
              t,
              _PassiveBlock(
                task: t,
                look: look,
                letter: letter,
                scale: _scale,
                marks: marks,
                place: timeline.placeOf(t, kitchen: kitchen),
                covers: [
                  for (final o in timeline.overlaysOn(t))
                    if (overs[o] case final box?)
                      (
                        top: box.top - _scale.y(timeline, t.start) - 1,
                        bottom:
                            box.top -
                            _scale.y(timeline, t.start) -
                            1 +
                            box.height +
                            2,
                      ),
                ],
              ),
            ),
        for (final t in tasks)
          if (t.kind == FeastTaskKind.hands)
            slotted(
              t,
              _HandsBlock(
                task: t,
                look: look,
                letter: letter,
                scale: _scale,
                marks: marks,
                timeUnder: true,
                place: timeline.placeOf(t, kitchen: kitchen),
                over: timeline.slotOf(t).over,
                height: overs[t]?.height,
              ),
            ),
      ],
    );
  }

  /// Where each job for hands over its dish's cooking is drawn: at its
  /// start, at least [feastOverLeast] tall, moved up or kept short where
  /// the next thing in its part of the lane, or the lane's end, comes first.
  Map<FeastTask, ({double top, double height})> _overBoxes(
    List<FeastTask> tasks,
  ) {
    const gap = 2.0;
    final least = feastOverLeast(_scale);
    final laneTop = _scale.y(timeline, timeline.start);
    final laneEnd = _scale.y(timeline, timeline.end);
    final out = Map<FeastTask, ({double top, double height})>.identity();
    ({double top, double bottom}) extent(FeastTask o) {
      if (out[o] case final b?) return (top: b.top, bottom: b.top + b.height);
      final top = _scale.y(timeline, o.start) + 1;
      return (top: top, bottom: top + _scale.blockHeight(o.minutes));
    }

    bool across(FeastSlot a, FeastSlot b) =>
        a.left < b.left + b.width - 0.001 && b.left < a.left + a.width - 0.001;

    for (final t in tasks) {
      final slot = timeline.slotOf(t);
      if (t.kind != FeastTaskKind.hands || !slot.over) continue;
      final top0 = _scale.y(timeline, t.start) + 1;
      final own = _scale.blockHeight(t.minutes);
      var below = laneEnd;
      var above = laneTop;
      void meet(double top, double bottom) {
        if (top > top0 + 0.5) {
          below = math.min(below, top - gap);
        } else if (bottom <= top0 + 0.5) {
          above = math.max(above, bottom + gap);
        }
      }

      for (final o in tasks) {
        if (identical(o, t)) continue;
        // The cooking it sits over is not in its way.
        final under =
            o.kind != FeastTaskKind.hands && o.start < t.end && t.start < o.end;
        if (under || !across(timeline.slotOf(o), slot)) continue;
        final e = extent(o);
        meet(e.top, e.bottom);
      }
      for (final g in freeWords) {
        final top = _scale.y(timeline, g.start) + 1;
        meet(top, top + g.minutes * _scale.perMinute - 2);
      }
      var top = top0;
      var height = math.max(own, least);
      if (top + height > below) {
        top = math.max(math.min(top0, above), below - height);
        height = math.max(own, below - top);
      }
      out[t] = (top: top, height: height);
    }
    return out;
  }
}

/// The least height of a job for hands over its dish's cooking: two lines of
/// its words.
double feastOverLeast(FeastTimelineScale scale) => 4 + 2 * scale.label * 1.25;

/// The oven's figure as a strip that turns from amber to red as it goes up,
/// numbered when the kitchen has more than one oven.
class _TempStrip extends StatelessWidget {
  const _TempStrip({required this.span, this.number});

  final FeastOvenSpan span;
  final int? number;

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
          number == null ? '${span.tempC}°C' : '$number · ${span.tempC}°C',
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
          opacity: marks.opacityOf(t),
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
          opacity: marks.opacityOf(t),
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

/// A lane's ground on the wide screen: a white column from the top line to
/// the last, and the now line across it, under the lane's blocks.
class _Lane extends StatelessWidget {
  const _Lane({required this.timeline, required this.scale, this.now});

  final FeastTimeline timeline;
  final FeastTimelineScale scale;

  /// The now line's minute.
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
    ],
  );
}

/// [block] at [t]'s time, in column `side.column` of `side.of` across the
/// phone's one column.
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

/// The time no job needs hands, hatched: one band across whatever the
/// caller's [Stack] spans from [left]. On the phone it says how long
/// ([words]); on the tablet a free lane says it ([_FreeWords]).
List<Widget> _freeBands(
  FeastTimeline timeline,
  FeastTimelineScale scale,
  FeastTimelineMarks marks, {
  double left = 3,
  bool words = true,
}) => [
  for (final gap in timeline.freeTime())
    Positioned(
      key: ValueKey('feast-free-${gap.start}'),
      left: left,
      right: 3,
      top: scale.y(timeline, gap.start) + 1,
      height: gap.minutes * scale.perMinute - 2,
      child: Opacity(
        opacity: marks.now != null && gap.end <= marks.now! ? 0.42 : 1,
        child: _FreeBlock(minutes: gap.minutes, words: words),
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
/// dish's lane ([timeUnder]), once the block is tall enough for both, with
/// where it is ([place]) under that, before the start when only one fits. A
/// block one line tall says its words and its place on that line. Over its
/// dish's cooking ([over]) it is edged in white. Too narrow for words, it
/// shows the dish's [letter].
class _HandsBlock extends StatelessWidget {
  const _HandsBlock({
    required this.task,
    required this.look,
    required this.letter,
    required this.scale,
    required this.marks,
    this.timeUnder = false,
    this.showTime = true,
    this.place,
    this.over = false,
    this.height,
  });

  final FeastTask task;
  final FeastDishLook look;
  final String letter;
  final FeastTimelineScale scale;
  final FeastTimelineMarks marks;
  final bool timeUnder;
  final bool showTime;
  final String? place;
  final bool over;

  /// How tall it is drawn, when not its minutes' height: a job over its
  /// dish's cooking, stretched to two lines.
  final double? height;

  /// The least height that holds a line of words and a line under it.
  static const _underLeast = 30.0;

  @override
  Widget build(BuildContext context) {
    final hue = feastHueOf(look);
    final height = this.height ?? scale.blockHeight(task.minutes);
    final radius = BorderRadius.circular(8);
    final under = timeUnder && showTime && height >= _underLeast;
    final labelStyle = marks.struck(
      task,
      ansiSans(
        size: scale.label,
        weight: FontWeight.w600,
        color: hue.onSolid,
        height: 1.2,
      ),
    );
    Widget words(double room, [String? text]) => _Plate(
      look: look,
      child: FeastWordSafeText(
        text ?? task.label,
        maxLines: _lines(room, scale.label),
        style: labelStyle,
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
      // The words first, in as many lines as they take and the height
      // holds; then, in what is left, where it is, then its start.
      content = _WordsThenWhatFits(
        room: height - 4,
        words: words(height),
        under: [
          time,
          if (place case final p?)
            _Plate(
              look: look,
              child: FeastWordSafeText(
                p,
                maxLines: 1,
                style: marks.struck(
                  task,
                  ansiSans(
                    size: scale.label - 1.5,
                    color: hue.onSolid,
                    height: 1.2,
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (timeUnder || !showTime || height < 18) {
      content = words(
        height,
        place == null ? task.label : '${task.label} · $place',
      );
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
      opacity: marks.opacityOf(task),
      child: marks.tappable(
        task,
        Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: hue.solid,
                borderRadius: radius,
                boxShadow: over
                    ? const [
                        BoxShadow(color: AnsiColors.surface, spreadRadius: 2),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: CustomPaint(
                  painter: FeastPatternPainter(
                    look.pattern,
                    hue.patternOnSolid,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: over ? 5 : 6),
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
                      alignment: under
                          ? Alignment.topLeft
                          : Alignment.centerLeft,
                    ),
                  ),
                ),
              ),
            ),
            if (marks.clashes.contains(task.id)) _ClashOutline(task: task),
          ],
        ),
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

/// Something cooking or waiting in a dish's lane: a tinted block,
/// solid-edged and ending in a bell when it is on a recipe timer, dashed when
/// it is only warming. It says where it is ([place]) under its name, and
/// fills up to now while it runs.
///
/// Its words keep clear of a job for hands drawn over it ([covers]): below
/// one at its top, above the next. A block covered from top to bottom says
/// them in the left side the job leaves.
class _PassiveBlock extends StatelessWidget {
  const _PassiveBlock({
    required this.task,
    required this.look,
    required this.letter,
    required this.scale,
    required this.marks,
    this.place,
    this.covers = const [],
  });

  final FeastTask task;
  final FeastDishLook look;
  final FeastTimelineScale scale;
  final FeastTimelineMarks marks;

  /// The dish's letter, drawn in a badge in place of the words when the
  /// block is too narrow to say them.
  final String letter;
  final String? place;

  /// The jobs for hands drawn over it, from its top, in start order.
  final List<({double top, double bottom})> covers;

  /// The least height the words are drawn in across the whole block.
  static const _wordsLeastHeight = 14.0;

  @override
  Widget build(BuildContext context) {
    final hue = feastHueOf(look);
    final timed = task.timer != null;
    final height = scale.blockHeight(task.minutes);
    final progress = marks.progress(task);
    final bell = timed && height >= 34;
    final radius = BorderRadius.circular(8);
    final bottom = bell ? 16.0 : 0.0;
    final band = feastWordsBand(height - bottom, covers);
    final across = band.bottom - band.top >= _wordsLeastHeight;
    final room = across ? band.bottom - band.top : height - bottom;
    final style = marks.struck(
      task,
      ansiSans(
        size: 10,
        weight: FontWeight.w600,
        color: hue.onTint,
        height: 1.15,
      ),
    );
    final lines = _lines(room, 10);
    final words = place == null || lines == 1
        ? FeastWordSafeText(
            place == null ? task.label : '${task.label} · $place',
            maxLines: lines,
            style: style,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FeastWordSafeText(task.label, maxLines: lines - 1, style: style),
              const SizedBox(height: 2),
              FeastWordSafeText(
                place!,
                maxLines: 1,
                style: marks.struck(
                  task,
                  ansiSans(size: 9.5, color: hue.onTint, height: 1.15),
                ),
              ),
            ],
          );
    final said = Padding(
      padding: const EdgeInsets.fromLTRB(5, 3, 4, 0),
      child: _fit(
        _WordsOrLetter(
          words: words,
          letter: _LetterBadge(letter: letter, hue: hue),
        ),
        alignment: Alignment.topLeft,
      ),
    );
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
          if (across)
            Positioned(
              left: 0,
              right: 0,
              top: band.top,
              height: band.bottom - band.top,
              child: said,
            )
          else
            Positioned.fill(
              bottom: bottom,
              child: FractionallySizedBox(
                alignment: Alignment.topLeft,
                widthFactor: 1 - kFeastOverWidth,
                child: said,
              ),
            ),
          if (bell)
            Positioned(
              left: 5,
              right: 4,
              bottom: 3,
              // Shrunk rather than cut in a narrow lane: the end time is the
              // point of the bell.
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
      key: ValueKey('feast-passive-${task.id}'),
      opacity: marks.opacityOf(task),
      child: marks.tappable(
        task,
        Stack(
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
      ),
    );
  }
}

/// Where a cooking block's words go, from its top, in a block [height] tall
/// with jobs for hands drawn over it at [covers] (in start order): below any
/// that sits at the top, and above the next one down.
@visibleForTesting
({double top, double bottom}) feastWordsBand(
  double height,
  List<({double top, double bottom})> covers,
) {
  // A job starting this near the words' top hides their first line.
  const near = 4.0;
  var top = 0.0;
  for (final c in covers) {
    if (c.top <= top + near && c.bottom > top) top = c.bottom;
  }
  var bottom = height;
  for (final c in covers) {
    if (c.top > top + near && c.top < bottom) bottom = c.top;
  }
  return (top: math.min(top, height), bottom: math.max(bottom, top));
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

/// Time no job needs hands: hatched, saying how long when [words].
class _FreeBlock extends StatelessWidget {
  const _FreeBlock({required this.minutes, this.words = true});

  final int minutes;
  final bool words;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: CustomPaint(
      painter: const _HatchPainter(),
      child: words ? _FreeWords(minutes: minutes) : const SizedBox.expand(),
    ),
  );
}

/// How long the free time is: `12 min free`, or `7 min` when it is short.
class _FreeWords extends StatelessWidget {
  const _FreeWords({required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) => _fit(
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
  const _Pill({
    required this.text,
    required this.fill,
    required this.ink,
    super.key,
  });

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
    decoration: BoxDecoration(
      color: hue.solid,
      borderRadius: BorderRadius.circular(size / 2),
    ),
    // Centred at its own width: an aligned box would stretch to its lane.
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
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
    ),
  );
}

/// A block's words, then under them whichever of the rest still fit in
/// [room], kept from the last back: a hands-on job's place before its start.
/// What does not fit is never laid out, painted or hit.
class _WordsThenWhatFits extends MultiChildRenderObjectWidget {
  _WordsThenWhatFits({
    required Widget words,
    required List<Widget> under,
    required this.room,
  }) : super(children: [words, ...under]);

  /// The height there is, from the top of the words.
  final double room;

  @override
  _RenderWordsThenWhatFits createRenderObject(BuildContext context) =>
      _RenderWordsThenWhatFits(room);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderWordsThenWhatFits renderObject,
  ) => renderObject.room = room;
}

class _RenderWordsThenWhatFits extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WordSafeParent>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WordSafeParent> {
  _RenderWordsThenWhatFits(this._room);

  static const _gap = 2.0;

  double _room;
  double get room => _room;
  set room(double value) {
    if (value == _room) return;
    _room = value;
    markNeedsLayout();
  }

  final _kept = <RenderBox>[];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WordSafeParent) {
      child.parentData = _WordSafeParent();
    }
  }

  @override
  void performLayout() {
    _kept.clear();
    final words = firstChild;
    if (words == null) {
      size = constraints.smallest;
      return;
    }
    final inner = BoxConstraints(maxWidth: constraints.maxWidth);
    words.layout(inner, parentUsesSize: true);
    final under = <RenderBox>[];
    for (var c = childAfter(words); c != null; c = childAfter(c)) {
      under.add(c);
    }
    var left = _room - words.size.height;
    final keep = <RenderBox>{};
    for (final c in under.reversed) {
      final h = c.getDryLayout(inner).height + _gap;
      if (h <= left) {
        keep.add(c);
        left -= h;
      }
    }
    var y = words.size.height;
    var width = words.size.width;
    (words.parentData! as _WordSafeParent).offset = Offset.zero;
    _kept.add(words);
    for (final c in under) {
      if (!keep.contains(c)) continue;
      c.layout(inner, parentUsesSize: true);
      y += _gap;
      (c.parentData! as _WordSafeParent).offset = Offset(0, y);
      y += c.size.height;
      width = math.max(width, c.size.width);
      _kept.add(c);
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final c in _kept) {
      context.paintChild(c, offset + (c.parentData! as _WordSafeParent).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final c in _kept.reversed) {
      final at = (c.parentData! as _WordSafeParent).offset;
      final hit = result.addWithPaintOffset(
        offset: at,
        position: position,
        hitTest: (result, transformed) =>
            c.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    _kept.forEach(visitor);
  }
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
  Size computeDryLayout(BoxConstraints constraints) {
    final wrapping = firstChild;
    final oneLine = wrapping == null ? null : childAfter(wrapping);
    if (wrapping == null || oneLine == null) return constraints.smallest;
    final paragraph = _paragraphIn(wrapping);
    final fits =
        paragraph == null ||
        !constraints.hasBoundedWidth ||
        _widestWord(paragraph) <= constraints.maxWidth;
    return (fits ? wrapping : oneLine).getDryLayout(constraints);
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
