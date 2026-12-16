/// What the timeline draws of a saved plan: a lane per dish and what sits
/// where in it, the free time when no job needs hands, the oven's
/// temperature, where each task is in the kitchen's words, and the kitchen's
/// timers. Pure Dart.
///
/// Nobody is named: the jobs are laid out by dish, never by cook. A lane is a
/// dish's, and only a dish's: there are no lanes for the oven's places or the
/// hob's rings, so nothing is drawn twice. Every task of a dish sits in its
/// lane, in the oven, on the hob, resting or in your hands; a dish with
/// nothing in the plan gets no lane.
library;

import 'package:meta/meta.dart';

import 'feast_plan.dart';
import 'feast_setup.dart';
import 'home_kitchen.dart';

/// How many hues the dish palette has. Dishes past it take the hues again
/// under a pattern, never a new hue.
const kFeastDishHues = 5;

/// The pattern over a dish's hue: none for the first [kFeastDishHues]
/// dishes, stripes for the next five, then dots.
enum FeastDishPattern { solid, striped, dotted }

/// Which of the palette's hues a dish takes, and under which pattern.
@immutable
class FeastDishLook {
  const FeastDishLook({required this.hue, required this.pattern});

  /// From 0 to [kFeastDishHues] − 1, in the palette's order.
  final int hue;
  final FeastDishPattern pattern;

  @override
  bool operator ==(Object other) =>
      other is FeastDishLook && other.hue == hue && other.pattern == pattern;

  @override
  int get hashCode => Object.hash(hue, pattern);

  @override
  String toString() => 'FeastDishLook($hue, ${pattern.name})';
}

/// The look of the dish at [index] in the feast's dish order: the five hues
/// in turn, plain, then striped, then dotted. A sixteenth dish starts the
/// round again.
FeastDishLook feastDishLook(int index) => FeastDishLook(
  hue: index % kFeastDishHues,
  pattern: FeastDishPattern
      .values[(index ~/ kFeastDishHues) % FeastDishPattern.values.length],
);

/// A run of one oven temperature, from the first time the oven is used at
/// it until the oven next changes.
@immutable
class FeastOvenSpan {
  const FeastOvenSpan({
    required this.start,
    required this.end,
    required this.tempC,
    this.fromC,
  });

  /// Minutes since the day's midnight.
  final int start;
  final int end;
  final int tempC;

  /// The temperature before this span, or null when the oven comes on here.
  final int? fromC;
}

/// One oven the plan uses, and its temperature over the day.
@immutable
class FeastOvenUse {
  const FeastOvenUse({required this.oven, required this.spans, this.number});

  final FeastOven oven;
  final List<FeastOvenSpan> spans;

  /// Counted from 1 in the kitchen's order when it has more than one oven,
  /// else null: *Oven 2*, or plain *Oven*.
  final int? number;

  /// How its blocks and pills name it: `Oven`, or `Oven 2`.
  String get title => number == null ? 'Oven' : 'Oven $number';
}

/// A stretch with no hands-on job anywhere in the kitchen.
@immutable
class FeastGap {
  const FeastGap(this.start, this.end);

  final int start;
  final int end;

  int get minutes => end - start;

  @override
  bool operator ==(Object other) =>
      other is FeastGap && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'FeastGap($start, $end)';
}

/// The shortest stretch drawn as free time. Shorter ones are the cooks
/// walking from one job to the next.
const kFeastShortestGap = 2;

/// Where a hands-on job sits among jobs at the same time: column `column`
/// of `of`, counted from 0, left to right.
typedef FeastSide = ({int column, int of});

/// Each of [sorted] (in start order) placed beside the jobs it overlaps.
///
/// Jobs that overlap, directly or through one another, form a run that
/// takes as many columns as the most jobs at once within it; each job takes
/// the leftmost column free at its start. A plan the checker passed never has
/// more hands-on jobs at once than its cooks, so it never takes more columns
/// than that; a clash kept may.
Map<FeastTask, FeastSide> feastSideBySide(List<FeastTask> sorted) {
  final out = Map<FeastTask, FeastSide>.identity();
  final run = <(FeastTask, int)>[];
  final ends = <int>[];
  var runEnd = -1;
  void close() {
    for (final (t, column) in run) {
      out[t] = (column: column, of: ends.length);
    }
    run.clear();
    ends.clear();
  }

  for (final t in sorted) {
    if (run.isNotEmpty && t.start >= runEnd) close();
    var column = ends.indexWhere((end) => end <= t.start);
    if (column < 0) {
      column = ends.length;
      ends.add(t.end);
    } else {
      ends[column] = t.end;
    }
    run.add((t, column));
    runEnd = run.length == 1 || t.end > runEnd ? t.end : runEnd;
  }
  close();
  return out;
}

/// How much of its dish's lane a hands-on job takes when it runs while that
/// dish cooks: the right side, a little over half, over the cooking block.
const kFeastOverWidth = 0.56;

/// Where a task sits across its dish's lane, in parts of the lane's width.
///
/// Something cooking or waiting keeps the whole lane. A hands-on job while
/// its dish cooks sits [over] the cooking block's right side
/// ([kFeastOverWidth]); two hands-on jobs of one dish at once split the lane
/// in two. Nothing is narrower than that, but for a plan whose dish runs
/// three things at once.
@immutable
class FeastSlot {
  const FeastSlot({required this.left, required this.width, this.over = false});

  static const whole = FeastSlot(left: 0, width: 1);

  final double left;
  final double width;

  /// Drawn over the dish's cooking, edged so it reads apart from it.
  final bool over;

  @override
  bool operator ==(Object other) =>
      other is FeastSlot &&
      other.left == left &&
      other.width == width &&
      other.over == over;

  @override
  int get hashCode => Object.hash(left, width, over);

  @override
  String toString() => 'FeastSlot($left, $width${over ? ', over' : ''})';
}

@immutable
class FeastTimeline {
  FeastTimeline._({
    required this.setup,
    required this.start,
    required this.end,
    required this.ovens,
    required this.dishes,
    required this.hands,
    required Map<String, List<FeastTask>> dishTasks,
    required Map<FeastTask, FeastSlot> slots,
    required this.timers,
    required this.railDishes,
    required Map<String, List<FeastTask>> rails,
    required this.firstHeat,
    required Map<String, String> letters,
  }) : _dishTasks = dishTasks,
       _slots = slots,
       _rails = rails,
       _letters = letters,
       _handSides = feastSideBySide(hands);

  /// Lays [plan] out against the [setup] it was checked against.
  factory FeastTimeline.of(FeastSetup setup, FeastPlan plan) {
    final tasks = [...plan.tasks]..sort(_byStart);
    final dishTasks = <String, List<FeastTask>>{};
    final hands = <FeastTask>[];
    final timers = <FeastTask>[];
    final rails = <String, List<FeastTask>>{};
    int? firstHeat;
    for (final t in tasks) {
      (dishTasks[t.dish] ??= []).add(t);
      if (t.kind == FeastTaskKind.hands) hands.add(t);
      final cooksAlone = t.kind == FeastTaskKind.passive;
      if (t.timer != null || (cooksAlone && t.station == null)) timers.add(t);
      if (t.timer != null || cooksAlone) (rails[t.dish] ??= []).add(t);
      if (t.isHeated) {
        firstHeat = firstHeat == null || t.start < firstHeat
            ? t.start
            : firstHeat;
      }
    }

    final several = setup.kitchen.ovens.length > 1;
    final ovens = <FeastOvenUse>[
      for (final (i, oven) in setup.kitchen.ovens.indexed)
        if (_ovenSpans(oven.id, tasks) case final spans when spans.isNotEmpty)
          FeastOvenUse(
            oven: oven,
            spans: spans,
            number: several ? i + 1 : null,
          ),
    ];
    // The feast's order, then any dish the setup does not name.
    final dishes = [
      for (final d in setup.dishes)
        if (dishTasks.containsKey(d.id)) d.id,
      for (final id in dishTasks.keys)
        if (setup.dishById(id) == null) id,
    ];

    var first = setup.serveAt;
    var last = setup.serveAt;
    for (final t in tasks) {
      if (t.start < first) first = t.start;
      if (t.end > last) last = t.end;
    }

    return FeastTimeline._(
      setup: setup,
      start: first - first % 10,
      end: last % 10 == 0 ? last : last - last % 10 + 10,
      ovens: ovens,
      dishes: dishes,
      hands: hands,
      dishTasks: dishTasks,
      slots: {for (final jobs in dishTasks.values) ..._slotsIn(jobs)},
      timers: timers,
      railDishes: [
        for (final d in setup.dishes)
          if (rails.containsKey(d.id)) d.id,
      ],
      rails: rails,
      firstHeat: firstHeat,
      letters: _dishLetters(setup.dishes),
    );
  }

  final FeastSetup setup;

  /// The first minute drawn, on a ten-minute line before the first task.
  final int start;

  /// The last minute drawn, on a ten-minute line at or after the serving
  /// time and the last task's end.
  final int end;

  /// The ovens the plan uses, in the kitchen's order: a temperature strip
  /// each beside the tablet's clock.
  final List<FeastOvenUse> ovens;

  /// The dishes with anything in the plan, in the feast's order: a lane each
  /// on the wide screen.
  final List<String> dishes;

  /// Every hands-on job, in start order: the phone's one column.
  final List<FeastTask> hands;

  /// What goes in the Timers list, in start order: every task on a recipe
  /// timer, and every task that cooks or waits alone with no station.
  final List<FeastTask> timers;

  /// The dishes with something cooking or timed, in the feast's order: the
  /// phone's thin bars, one column each.
  final List<String> railDishes;

  /// When the first pan goes on (the first [FeastTask.isHeated] task: an
  /// oven warming up is not one), or null for a plan that never heats
  /// anything.
  final int? firstHeat;

  final Map<String, List<FeastTask>> _dishTasks;
  final Map<FeastTask, FeastSlot> _slots;
  final Map<FeastTask, FeastSide> _handSides;
  final Map<String, List<FeastTask>> _rails;
  final Map<String, String> _letters;

  int get serveAt => setup.serveAt;

  /// Everything [dishId] has in the plan, in start order: its lane.
  List<FeastTask> dishTasks(String dishId) => _dishTasks[dishId] ?? const [];

  /// Where [t] sits across its dish's lane.
  FeastSlot slotOf(FeastTask t) => _slots[t] ?? FeastSlot.whole;

  /// The hands-on jobs drawn over [t] while it cooks, in start order.
  List<FeastTask> overlaysOn(FeastTask t) => [
    for (final o in dishTasks(t.dish))
      if (o.kind == FeastTaskKind.hands &&
          slotOf(o).over &&
          o.start < t.end &&
          t.start < o.end)
        o,
  ];

  /// Where hands-on job [t] sits in the phone's one column, beside every
  /// other job at the same time.
  FeastSide sideInAll(FeastTask t) => _handSides[t] ?? (column: 0, of: 1);

  /// What cooks or is timed for [dishId], in start order.
  List<FeastTask> rails(String dishId) => _rails[dishId] ?? const [];

  /// The dish's place in the feast's order, or the end for one the setup
  /// does not name.
  int dishIndex(String dishId) {
    final i = setup.dishes.indexWhere((d) => d.id == dishId);
    return i < 0 ? setup.dishes.length : i;
  }

  FeastDishLook lookOf(String dishId) => feastDishLook(dishIndex(dishId));

  /// The dish's name, or its id when the setup does not name it.
  String dishTitle(String dishId) => setup.dishById(dishId)?.title ?? dishId;

  /// The letter at the head of the dish's rail: its first, or its first two
  /// when another dish starts with the same one.
  String letterOf(String dishId) => _letters[dishId] ?? '?';

  /// The stretches with no hands-on job anywhere, from the top of the
  /// timeline to the serving time, each at least [kFeastShortestGap]
  /// minutes. Jobs at the same time count once.
  List<FeastGap> freeTime() {
    final gaps = <FeastGap>[];
    var at = start;
    for (final t in hands) {
      if (t.start - at >= kFeastShortestGap) gaps.add(FeastGap(at, t.start));
      if (t.end > at) at = t.end;
    }
    if (serveAt - at >= kFeastShortestGap) gaps.add(FeastGap(at, serveAt));
    return gaps;
  }

  /// The first lane with nothing in it for the whole of [gap], where its
  /// words go; null when every lane has something cooking, and then the
  /// hatching says it alone.
  String? freeLane(FeastGap gap) {
    for (final id in dishes) {
      if (!dishTasks(id).any((t) => t.start < gap.end && gap.start < t.end)) {
        return id;
      }
    }
    return null;
  }

  /// Where [t] is, in the kitchen's words: `Oven · top shelf`, `Oven 2 ·
  /// bottom shelf`, `Hob · ring 1`; null for a task with no station, such
  /// as a rest. An oven's shelves come from the home's [kitchen] while it
  /// still matches the one the plan was made for (a place is a sheet, so
  /// two sheets to a shelf share its words); otherwise the plan's place.
  String? placeOf(FeastTask t, {HomeKitchen? kitchen}) => switch (t.station) {
    null => null,
    HobStation(:final ring) => 'Hob · ring $ring',
    OvenStation(:final ovenId, :final shelf) => _ovenPlace(
      ovenId,
      shelf,
      kitchen,
    ),
  };

  String _ovenPlace(String ovenId, int place, HomeKitchen? kitchen) {
    final ovens = setup.kitchen.ovens;
    final i = ovens.indexWhere((o) => o.id == ovenId);
    final title = ovens.length > 1 && i >= 0 ? 'Oven ${i + 1}' : 'Oven';
    if (i < 0) return title;
    final places = ovens[i].shelves;
    final home = kitchen?.toSetup().ovens ?? const <FeastOven>[];
    final h = home.indexWhere((o) => o.id == ovenId && o.shelves == places);
    final String? where;
    if (h >= 0) {
      final o = kitchen!.ovens[h];
      final index = ((place - 1) ~/ o.sheets).clamp(0, o.shelves - 1);
      where = _shelfWords(index, o.shelves);
    } else {
      where = places == 1 ? null : 'place $place';
    }
    return where == null ? title : '$title · $where';
  }

  /// The timers running at [now], soonest to end first.
  List<FeastTask> runningAt(int now) => [
    for (final t in timers)
      if (t.start <= now && now < t.end) t,
  ]..sort((a, b) => a.end.compareTo(b.end));

  /// The timers still to start after [now], or every timer when [now] is
  /// null (the plan read on another day), in start order.
  List<FeastTask> comingAfter(int? now) => [
    for (final t in timers)
      if (now == null || t.start > now) t,
  ];
}

/// Each of one dish's [jobs] (in start order) placed across its lane.
Map<FeastTask, FeastSlot> _slotsIn(List<FeastTask> jobs) {
  final cooking = [
    for (final t in jobs)
      if (t.kind != FeastTaskKind.hands) t,
  ];
  final hands = [
    for (final t in jobs)
      if (t.kind == FeastTaskKind.hands) t,
  ];
  final out = Map<FeastTask, FeastSlot>.identity();
  for (final MapEntry(key: t, value: side) in feastSideBySide(
    cooking,
  ).entries) {
    out[t] = _split(side);
  }
  for (final MapEntry(key: t, value: side) in feastSideBySide(hands).entries) {
    final over = cooking.any((c) => c.start < t.end && t.start < c.end);
    out[t] = side.of > 1
        ? _split(side, over: over)
        : over
        ? const FeastSlot(
            left: 1 - kFeastOverWidth,
            width: kFeastOverWidth,
            over: true,
          )
        : FeastSlot.whole;
  }
  return out;
}

FeastSlot _split(FeastSide side, {bool over = false}) => side.of == 1
    ? FeastSlot.whole
    : FeastSlot(left: side.column / side.of, width: 1 / side.of, over: over);

/// Shelf [index] (from 0 at the top) of [count], in a cook's words; null for
/// an oven of one shelf, where `Oven` says it.
String? _shelfWords(int index, int count) {
  if (count == 1) return null;
  if (index == 0) return 'top shelf';
  if (index == count - 1) return 'bottom shelf';
  if (count == 3) return 'middle shelf';
  return 'shelf ${index + 1}';
}

int _byStart(FeastTask a, FeastTask b) {
  final s = a.start.compareTo(b.start);
  return s != 0 ? s : a.end.compareTo(b.end);
}

/// The oven's temperature from its first use to its last, one span per
/// change. Between two uses at one figure the oven stays on.
List<FeastOvenSpan> _ovenSpans(String ovenId, List<FeastTask> sorted) {
  final spans = <FeastOvenSpan>[];
  for (final t in sorted) {
    final station = t.station;
    if (station is! OvenStation || station.ovenId != ovenId) continue;
    final last = spans.isEmpty ? null : spans.last;
    if (last != null && last.tempC == station.tempC) {
      if (t.end > last.end) {
        spans[spans.length - 1] = FeastOvenSpan(
          start: last.start,
          end: t.end,
          tempC: last.tempC,
          fromC: last.fromC,
        );
      }
      continue;
    }
    final begin = t.start;
    if (last != null && last.end > begin) {
      // A change cuts the span before it short; a clash kept may overlap.
      spans[spans.length - 1] = FeastOvenSpan(
        start: last.start,
        end: begin,
        tempC: last.tempC,
        fromC: last.fromC,
      );
    }
    spans.add(
      FeastOvenSpan(
        start: begin,
        end: t.end,
        tempC: station.tempC,
        fromC: last?.tempC,
      ),
    );
  }
  return spans;
}

Map<String, String> _dishLetters(List<FeastDish> dishes) {
  String first(String title, int n) {
    final letters = title.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    if (letters.isEmpty) return '?';
    final cut = letters.length < n ? letters.length : n;
    final head = letters.substring(0, cut);
    return head[0].toUpperCase() + head.substring(1).toLowerCase();
  }

  final counts = <String, int>{};
  for (final d in dishes) {
    final one = first(d.title, 1);
    counts[one] = (counts[one] ?? 0) + 1;
  }
  return {
    for (final d in dishes)
      d.id: counts[first(d.title, 1)]! > 1
          ? first(d.title, 2)
          : first(d.title, 1),
  };
}
