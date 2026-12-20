/// The first draft of a feast's plan, written by code. Pure Dart.
///
/// The draft is mechanical: every dish at its recipe's temperature and
/// times, timed back from serving, its dry prep before the heat. Code writes
/// it so the model never writes a whole plan: the collation's first turn
/// carries it as check `c1` with what the checker says of it, and the model
/// works only in patches from there (`supabase/functions/_shared/
/// feast_checks.ts`). It settles nothing that is the cook's: where dishes
/// want the oven at two temperatures, the same shelf, more hands than there
/// are cooks, or a result waits past its hold, the draft keeps the clash and
/// the checker gathers it into a stretch.
///
/// - Every breakdown task is a plan task under its own id, with its label,
///   kind, waits, sources, hold and timer as the breakdown gives them.
/// - A task on a recipe timer runs the timer's low end; any other runs the
///   high end of its breakdown range.
/// - Each task ends as late as what waits on it allows, and a task nothing
///   waits on ends at serving: so a dish's last heat ends at serving less
///   its own rest and finishing. An oven warming that nothing waits on ends
///   when its dish first goes in.
/// - Dry prep (a hands-on prep task at no station, waiting only on other dry
///   prep) is moved before the first heat, back to back across as many lanes
///   as there are cooks, the prep needed latest nearest the heat.
/// - Each oven task is at its recipe's figure (the dish's own other figure,
///   or 180°C, when the breakdown names none). In time order, every oven or
///   hob task takes the shelf or ring its dish's last one there had when it
///   is free, else the first one free; with none free it takes the dish's
///   own (or the first), and the checker names the clash.
/// - Like prep is not grouped across dishes: merging labels is wording,
///   which is the model's, by patch.
library;

import 'dart:math' as math;

import 'feast_breakdown.dart';
import 'feast_check.dart';
import 'feast_plan.dart';
import 'feast_setup.dart';

/// The oven figure a task whose breakdown names none, in a dish that names
/// none either, is set to.
const kFeastPlanDraftFallbackTempC = 180;

/// [setup]'s draft from [breakdowns]; see the library doc.
FeastPlan feastPlanDraft(FeastSetup setup, List<FeastBreakdown> breakdowns) {
  final entries = <_Entry>[];
  final byId = <String, _Entry>{};
  for (final b in breakdowns) {
    for (final t in b.tasks) {
      if (byId.containsKey(t.id)) continue;
      final e = _Entry(b.dish, t, entries.length, _minutes(t, setup));
      entries.add(e);
      byId[t.id] = e;
    }
  }
  for (final e in entries) {
    for (final dep in e.task.after) {
      if (dep != e.task.id) byId[dep]?.followers.add(e);
    }
  }

  // Timed back from serving: each ends when the first thing waiting on it
  // starts, and what nothing waits on ends at the table.
  final ends = <String, int>{};
  final visiting = <String>{};
  int latestEnd(_Entry e) {
    final known = ends[e.task.id];
    if (known != null) return known;
    if (!visiting.add(e.task.id)) return setup.serveAt;
    var end = setup.serveAt;
    for (final f in e.followers) {
      end = math.min(end, latestEnd(f) - f.minutes);
    }
    visiting.remove(e.task.id);
    return ends[e.task.id] = end;
  }

  for (final e in entries) {
    e.start = latestEnd(e) - e.minutes;
  }
  // An oven warming that nothing waits on is warm when its dish goes in.
  for (final e in entries) {
    if (!_warmUp(e.task) || e.followers.isNotEmpty) continue;
    final goesIn = [
      for (final o in entries)
        if (o.dish == e.dish &&
            o.task.place == FeastPlace.oven &&
            !_warmUp(o.task))
          o.start,
    ];
    if (goesIn.isNotEmpty) e.start = goesIn.reduce(math.min) - e.minutes;
  }

  // Dry prep before the heat goes on.
  final heated = [
    for (final e in entries)
      if (_heated(e.task)) e,
  ];
  if (heated.isNotEmpty) {
    final heatAt = heated.map((e) => e.start).reduce(math.min);
    final prepMemo = <String, bool>{};
    bool dryPrep(_Entry e) {
      final known = prepMemo[e.task.id];
      if (known != null) return known;
      prepMemo[e.task.id] = false; // A circle of waits is not prep.
      final t = e.task;
      final atTheBoard =
          t.kind == FeastTaskKind.hands &&
          t.place == FeastPlace.none &&
          _isPrep(t, setup);
      return prepMemo[t.id] =
          atTheBoard &&
          t.after.every((dep) {
            final d = byId[dep];
            return d == null || dryPrep(d);
          });
    }

    final prep =
        [
          for (final e in entries)
            if (dryPrep(e)) e,
        ]..sort((a, b) {
          final byEnd = b.end.compareTo(a.end);
          return byEnd != 0 ? byEnd : b.index.compareTo(a.index);
        });
    final lanes = List.filled(math.max(1, setup.cooks), heatAt);
    for (final e in prep) {
      var bound = heatAt;
      for (final f in e.followers) {
        bound = math.min(bound, f.start);
      }
      var lane = 0;
      for (var i = 1; i < lanes.length; i++) {
        if (math.min(lanes[i], bound) > math.min(lanes[lane], bound)) lane = i;
      }
      final end = math.min(lanes[lane], bound);
      e.start = end - e.minutes;
      lanes[lane] = e.start;
    }
  }

  // Shelves and rings, in time order.
  final dishTemps = <String, int>{};
  for (final e in entries) {
    final temp = e.task.tempC;
    if (e.task.place == FeastPlace.oven && temp != null) {
      dishTemps.putIfAbsent(e.dish, () => temp);
    }
  }
  final byTime = [
    for (final e in entries)
      if (e.task.place != FeastPlace.none) e,
  ]..sort(_inTimeOrder);
  final booked = <FeastStation, List<_Entry>>{};
  final last = <(String, bool), FeastStation>{};
  bool free(FeastStation slot, _Entry e) =>
      !(booked[_slotOf(slot)] ?? const <_Entry>[]).any(e.overlaps);
  for (final e in byTime) {
    final oven = e.task.place == FeastPlace.oven;
    final temp =
        e.task.tempC ?? dishTemps[e.dish] ?? kFeastPlanDraftFallbackTempC;
    FeastStation at(FeastStation slot) => switch (slot) {
      OvenStation(:final ovenId, :final shelf) => OvenStation(
        ovenId: ovenId,
        shelf: shelf,
        tempC: temp,
      ),
      HobStation() => slot,
    };
    final slots = <FeastStation>[
      // The dish's own shelf or ring: where its last task there was.
      ?last[(e.dish, oven)],
      if (oven)
        for (final o in setup.kitchen.ovens)
          for (var shelf = 1; shelf <= o.shelves; shelf++)
            OvenStation(ovenId: o.id, shelf: shelf, tempC: temp)
      else
        for (var ring = 1; ring <= setup.kitchen.hobRings; ring++)
          HobStation(ring: ring),
    ];
    final chosen =
        slots.where((s) => free(s, e)).firstOrNull ??
        slots.firstOrNull ??
        (oven
            ? OvenStation(
                ovenId: setup.kitchen.ovens.firstOrNull?.id ?? 'oven',
                shelf: 1,
                tempC: temp,
              )
            : const HobStation(ring: 1));
    e.station = at(chosen);
    (booked[_slotOf(chosen)] ??= []).add(e);
    last[(e.dish, oven)] = chosen;
  }

  return FeastPlan(
    tasks: [
      for (final e in [...entries]..sort(_inTimeOrder))
        FeastTask(
          id: e.task.id,
          dish: e.dish,
          label: e.task.label,
          kind: e.task.kind,
          start: e.start,
          minutes: e.minutes,
          station: e.station,
          after: e.task.after,
          holdsMinutes: e.task.holdsMinutes,
          sources: e.task.sources.toSet(),
          timer: e.task.timer,
        ),
    ],
  );
}

/// The draft as the collation's first turn carries it: check `c1`, its plan
/// and what the checker says of it, `{check, plan, ok, violations,
/// clashes}`.
Map<String, Object?> feastPlanDraftCheck(
  FeastSetup setup,
  List<FeastBreakdown> breakdowns,
) {
  final plan = feastPlanDraft(setup, breakdowns);
  final violations = checkFeast(setup, plan);
  return {
    'check': 'c1',
    'plan': plan.toJson(),
    'ok': violations.isEmpty,
    'violations': [for (final v in violations) v.toJson()],
    'clashes': [
      for (final c in feastClashStretches(setup, plan, violations)) c.toJson(),
    ],
  };
}

class _Entry {
  _Entry(this.dish, this.task, this.index, this.minutes);

  final String dish;
  final FeastBreakdownTask task;
  final int index;
  final int minutes;
  final List<_Entry> followers = [];
  int start = 0;
  FeastStation? station;

  int get end => start + minutes;

  /// As [FeastTask.overlaps].
  bool overlaps(_Entry other) => start < other.end && other.start < end;
}

int _inTimeOrder(_Entry a, _Entry b) {
  final byStart = a.start.compareTo(b.start);
  return byStart != 0 ? byStart : a.index.compareTo(b.index);
}

/// A shelf or ring, whatever the temperature set on it.
FeastStation _slotOf(FeastStation s) => switch (s) {
  OvenStation(:final ovenId, :final shelf) => OvenStation(
    ovenId: ovenId,
    shelf: shelf,
    tempC: 0,
  ),
  HobStation() => s,
};

/// A recipe timer's low end, at least, for a task on one; the high end of
/// its range for any other.
int _minutes(FeastBreakdownTask t, FeastSetup setup) {
  var timed = t.timer != null;
  var least = t.timer == null ? 0 : (t.timer!.lowSeconds + 59) ~/ 60;
  for (final s in t.sources) {
    if (!s.startsWith('timer:')) continue;
    timed = true;
    final timer = setup.timers[s.substring('timer:'.length)];
    if (timer != null) least = math.max(least, (timer.lowSeconds + 59) ~/ 60);
  }
  return math.max(timed ? t.minutesLow : t.minutesHigh, least);
}

/// On the heat, as [FeastTask.isHeated] reads the plan task it becomes: at
/// a station, and not an empty oven warming.
bool _heated(FeastBreakdownTask t) => t.place != FeastPlace.none && !_warmUp(t);

/// An empty oven warming, as [FeastTask.isWarmUp] reads it.
bool _warmUp(FeastBreakdownTask t) =>
    t.place == FeastPlace.oven &&
    t.kind == FeastTaskKind.passive &&
    t.after.isEmpty &&
    t.timer == null &&
    !t.sources.any((s) => s.startsWith('timer:') || s.startsWith('line:'));

/// Dry prep as the checker reads it: the line notes the recipes count as
/// work, or a task its breakdown marks prep.
bool _isPrep(FeastBreakdownTask t, FeastSetup setup) =>
    t.prep ||
    (t.sources.isNotEmpty &&
        t.sources.every(
          (s) => s.startsWith('line:') && setup.requiredSources.contains(s),
        ));
