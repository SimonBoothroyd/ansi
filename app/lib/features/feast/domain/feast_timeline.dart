/// What the timeline draws of a saved plan: the lanes it uses, what runs in
/// each, the free time between a cook's jobs, the oven's temperature, and
/// the kitchen's timers. Pure Dart.
///
/// The timeline uses only what the plan uses: an oven's sheet place, a hob
/// ring or a cook with nothing in the plan gets no lane. A task with no
/// station that cooks or waits by itself (cooling, resting, standing) gets no
/// lane either; it is one of the [FeastTimeline.timers], with an hourglass.
library;

import 'package:meta/meta.dart';

import 'feast_plan.dart';
import 'feast_setup.dart';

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

/// One oven the plan uses: the sheet places it puts something on, and its
/// temperature over the day.
@immutable
class FeastOvenUse {
  const FeastOvenUse({
    required this.oven,
    required this.places,
    required this.spans,
  });

  final FeastOven oven;

  /// The places used, counted from 1 as the plan's `shelf` counts them.
  final List<int> places;
  final List<FeastOvenSpan> spans;
}

/// A cook's time with nothing in their hands.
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

/// The shortest stretch drawn as free time. Shorter ones are the cook
/// walking from one job to the next.
const kFeastShortestGap = 2;

@immutable
class FeastTimeline {
  const FeastTimeline._({
    required this.setup,
    required this.start,
    required this.end,
    required this.ovens,
    required this.rings,
    required this.cooks,
    required Map<String, List<FeastTask>> ovenTasks,
    required Map<int, List<FeastTask>> ringTasks,
    required Map<String, List<FeastTask>> cookTasks,
    required this.timers,
    required this.railDishes,
    required Map<String, List<FeastTask>> rails,
    required this.firstHeat,
    required Map<String, String> letters,
  }) : _ovenTasks = ovenTasks,
       _ringTasks = ringTasks,
       _cookTasks = cookTasks,
       _rails = rails,
       _letters = letters;

  /// Lays [plan] out against the [setup] it was checked against.
  factory FeastTimeline.of(FeastSetup setup, FeastPlan plan) {
    final tasks = [...plan.tasks]..sort(_byStart);
    final ovenTasks = <String, List<FeastTask>>{};
    final ringTasks = <int, List<FeastTask>>{};
    final cookTasks = <String, List<FeastTask>>{};
    final timers = <FeastTask>[];
    final rails = <String, List<FeastTask>>{};
    int? firstHeat;
    for (final t in tasks) {
      switch (t.station) {
        case OvenStation(:final ovenId, :final shelf):
          (ovenTasks[_placeKey(ovenId, shelf)] ??= []).add(t);
        case HobStation(:final ring):
          (ringTasks[ring] ??= []).add(t);
        case null:
          break;
      }
      final cook = t.cook;
      if (t.kind == FeastTaskKind.hands && cook != null) {
        (cookTasks[cook] ??= []).add(t);
      }
      final cooksAlone = t.kind == FeastTaskKind.passive;
      if (t.timer != null || (cooksAlone && t.station == null)) timers.add(t);
      if (t.timer != null || cooksAlone) (rails[t.dish] ??= []).add(t);
      if (t.station != null && !_isPreheat(t)) {
        firstHeat = firstHeat == null || t.start < firstHeat
            ? t.start
            : firstHeat;
      }
    }

    final ovens = <FeastOvenUse>[
      for (final oven in setup.kitchen.ovens)
        if (_ovenSpans(oven.id, tasks) case final spans when spans.isNotEmpty)
          FeastOvenUse(
            oven: oven,
            places: [
              for (var p = 1; p <= oven.shelves; p++)
                if (ovenTasks.containsKey(_placeKey(oven.id, p))) p,
            ],
            spans: spans,
          ),
    ];
    final rings = ringTasks.keys.toList()..sort();
    final cooks = [
      for (final c in setup.cooks)
        if (cookTasks.containsKey(c.id)) c,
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
      rings: rings,
      cooks: cooks,
      ovenTasks: ovenTasks,
      ringTasks: ringTasks,
      cookTasks: cookTasks,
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

  /// The ovens the plan uses, in the kitchen's order.
  final List<FeastOvenUse> ovens;

  /// The hob rings the plan uses, lowest first.
  final List<int> rings;

  /// The cooks with something in their hands, in the feast's order.
  final List<FeastCook> cooks;

  /// What goes in the Timers list, in start order: every task on a recipe
  /// timer, and every task that cooks or waits alone with no station.
  final List<FeastTask> timers;

  /// The dishes with something cooking or timed, in the feast's order: the
  /// phone's thin bars, one column each.
  final List<String> railDishes;

  /// When the first pan goes on (an oven or hob task other than an empty
  /// oven warming up), or null for a plan that never heats anything.
  final int? firstHeat;

  final Map<String, List<FeastTask>> _ovenTasks;
  final Map<int, List<FeastTask>> _ringTasks;
  final Map<String, List<FeastTask>> _cookTasks;
  final Map<String, List<FeastTask>> _rails;
  final Map<String, String> _letters;

  int get serveAt => setup.serveAt;

  /// What is on [place] of oven [ovenId], in start order.
  List<FeastTask> ovenTasks(String ovenId, int place) =>
      _ovenTasks[_placeKey(ovenId, place)] ?? const [];

  /// What is on [ring], in start order.
  List<FeastTask> ringTasks(int ring) => _ringTasks[ring] ?? const [];

  /// [cookId]'s hands-on jobs, in start order.
  List<FeastTask> cookTasks(String cookId) => _cookTasks[cookId] ?? const [];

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

  /// [cookId]'s free stretches from the top of the timeline to the serving
  /// time, each at least [kFeastShortestGap] minutes. Overlapping jobs (a
  /// clash kept) count once.
  List<FeastGap> freeTime(String cookId) {
    final gaps = <FeastGap>[];
    var at = start;
    for (final t in cookTasks(cookId)) {
      if (t.start - at >= kFeastShortestGap) gaps.add(FeastGap(at, t.start));
      if (t.end > at) at = t.end;
    }
    if (serveAt - at >= kFeastShortestGap) gaps.add(FeastGap(at, serveAt));
    return gaps;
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

int _byStart(FeastTask a, FeastTask b) {
  final s = a.start.compareTo(b.start);
  return s != 0 ? s : a.end.compareTo(b.end);
}

String _placeKey(String ovenId, int place) => '$ovenId#$place';

/// An empty oven warming up: a passive oven task that waits on nothing, as
/// the checker reads it. It is not the first pan on.
bool _isPreheat(FeastTask t) =>
    t.kind == FeastTaskKind.passive &&
    t.station is OvenStation &&
    t.after.isEmpty;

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
