/// Editing the plan by hand: a step dropped somewhere else in the list, or
/// changed, added or taken out. Pure Dart.
///
/// The cook chooses the order; the times are worked out here, on the device,
/// so it works offline and never asks Claude. A step dropped takes the first
/// time that fits where it was put; what waits on it follows, no further
/// than it must; and dinner moves only when something would end after it.
/// What does not fit is never refused: it is said, about that move only,
/// with the nearest time that does.
library;

import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'feast_check.dart';
import 'feast_clock.dart';
import 'feast_live.dart';
import 'feast_plan.dart';
import 'feast_setup.dart';
import 'feast_steps.dart';

/// How far past where a step was dropped a time that fits is looked for.
const _looksAhead = 180;

/// A change to the plan, worked out and not yet saved. Its times are the
/// live plan's.
@immutable
class FeastEditDraft {
  const FeastEditDraft({
    required this.taskId,
    required this.changes,
    required this.serveAt,
    this.start,
    this.clashes = const [],
    this.fits,
    this.waitsFor,
  });

  /// The task the cook changed.
  final String taskId;

  /// When it now starts; null when it was taken out.
  final int? start;

  /// Every task this changes, as it now is; null for one taken out.
  final Map<String, FeastTask?> changes;

  /// When dinner is after it.
  final int serveAt;

  /// What this change makes clash, as the kitchen says it.
  final List<String> clashes;

  /// The next time it would fit without a clash, when it clashes and there
  /// is one.
  final int? fits;

  /// What it has to wait for, when it was dropped above that.
  final FeastTask? waitsFor;
}

@immutable
class FeastEditor {
  FeastEditor({
    required this.setup,
    required this.plan,
    required this.live,
    this.now,
  }) : _before = _clashing(setup, plan, live, now);

  /// The setup, with dinner where it is now.
  final FeastSetup setup;

  /// The live plan, and what the kitchen has done to it.
  final FeastPlan plan;
  final FeastLive live;

  /// Minutes since the feast day's midnight; null on any day but the
  /// feast's, when nothing is under way.
  final int? now;

  final List<FeastViolation> _before;

  /// Whether [t] is under way or done, so stays as it is.
  bool isLocked(FeastTask t) => live.isStarted(t.id) || live.isTicked(t.id);

  /// [t] dropped between the steps [above] and [below], either null at an
  /// end of the list.
  FeastEditDraft drop(FeastTask t, {FeastStep? above, FeastStep? below}) {
    FeastTask? waitsFor;
    var from = now ?? 0;
    if (above != null && above.at > from) from = above.at;
    for (final id in t.after) {
      final need = plan.taskById(id);
      if (need == null || live.isTicked(id) || need.end <= from) continue;
      from = need.end;
      waitsFor = need;
    }
    // Dropped above what it needs, it goes after that instead, wherever
    // that is in the list.
    final under = below != null && below.at < from ? null : below;
    final last = under?.at ?? from + _looksAhead;
    int? first;
    for (var at = from; at <= last; at++) {
      final placed = _place(t.movedTo(at));
      if (!_inOrder(placed.changes, t, above, under)) continue;
      first ??= at;
      if (placed.clashes.isEmpty) {
        return _draft(placed, waitsFor: below == under ? null : waitsFor);
      }
    }
    return _withFit(
      _place(t.movedTo(first ?? from)),
      waitsFor: below == under ? null : waitsFor,
    );
  }

  /// The plan with [t] as it now is, changed or added, at the time it says.
  FeastEditDraft change(FeastTask t) => _withFit(_place(t));

  /// The plan without [t]. What waited on it waits on what it waited for.
  FeastEditDraft remove(FeastTask t) => FeastEditDraft(
    taskId: t.id,
    changes: {
      t.id: null,
      for (final n in plan.tasks)
        if (n.after.contains(t.id))
          n.id: n.copyWith(
            after: {
              for (final id in n.after)
                if (id == t.id) ...t.after else id,
            }.toList(),
          ),
    },
    serveAt: setup.serveAt,
  );

  /// The recipe work nothing would cover with [t] gone, as its refs.
  Set<String> uncoveredWithout(FeastTask t) {
    final others = {
      for (final o in plan.tasks)
        if (o.id != t.id) ...o.sources,
    };
    return {
      for (final s in t.sources)
        if (setup.requiredSources.contains(s) && !others.contains(s)) s,
    };
  }

  /// [draft]'s tasks as an edit keeps them: before the nudges and the extra
  /// minutes that are replayed over it.
  Map<String, FeastTask?> stored(FeastEditDraft draft) => {
    for (final MapEntry(:key, :value) in draft.changes.entries)
      key: value?.copyWith(
        start: (value.start - live.nudgedFor(key)).clamp(0, kMinutesInDay - 1),
        minutes: math.max(0, value.minutes - (live.extended[key] ?? 0)),
      ),
  };

  /// Dinner as an edit keeps it; null when [draft] leaves it.
  int? storedServeAt(FeastEditDraft draft) =>
      draft.serveAt == setup.serveAt ? null : draft.serveAt - live.nudgedBy;

  FeastEditDraft _withFit(_Placed placed, {FeastTask? waitsFor}) {
    if (placed.clashes.isEmpty) return _draft(placed, waitsFor: waitsFor);
    final t = placed.task;
    for (var at = t.start + 1; at <= t.start + _looksAhead; at++) {
      if (_place(t.movedTo(at)).clashes.isEmpty) {
        return _draft(placed, waitsFor: waitsFor, fits: at);
      }
    }
    return _draft(placed, waitsFor: waitsFor);
  }

  FeastEditDraft _draft(_Placed p, {FeastTask? waitsFor, int? fits}) =>
      FeastEditDraft(
        taskId: p.task.id,
        start: p.task.start,
        changes: p.changes,
        serveAt: p.serveAt,
        clashes: {for (final v in p.clashes) _said(v, p)}.toList(),
        fits: fits,
        waitsFor: waitsFor,
      );

  /// The plan with [task] as given and everything that follows from it: what
  /// goes on with it (a rest after its roast, the batter in once the fat has
  /// heated) stays right behind, and what waits on it starts no earlier than
  /// it ends.
  _Placed _place(FeastTask task) {
    final changes = <String, FeastTask>{task.id: task};
    final old = plan.taskById(task.id);
    // What heats in its place for it goes with it when it moves later.
    if (old != null && task.start > old.start) {
      for (final id in task.after) {
        final heats = plan.taskById(id);
        if (heats == null ||
            isLocked(heats) ||
            heats.kind != FeastTaskKind.passive ||
            heats.station == null ||
            heats.station != old.station ||
            heats.end != old.start) {
          continue;
        }
        changes[id] = heats.movedTo(task.start - heats.minutes);
      }
    }
    final queue = [task.id];
    final seen = <String, int>{};
    while (queue.isNotEmpty) {
      final id = queue.removeAt(0);
      // Tasks that wait on each other in a circle would go round for ever.
      if ((seen[id] = (seen[id] ?? 0) + 1) > plan.tasks.length) continue;
      for (final t in plan.tasks) {
        if (t.id == task.id || !t.after.contains(id) || isLocked(t)) continue;
        final was = changes[t.id] ?? t;
        final free = _freeAt(t, changes);
        final goesOn =
            t.kind == FeastTaskKind.passive &&
            t.start == _freeAt(t, const {}) &&
            (t.station == null ||
                t.after.any((a) => plan.taskById(a)?.station == t.station));
        final start = goesOn || was.start < free ? free : was.start;
        if (start == was.start) continue;
        changes[t.id] = t.movedTo(start);
        queue.add(t.id);
      }
    }
    var serveAt = setup.serveAt;
    for (final t in changes.values) {
      if (t.end > serveAt) serveAt = t.end;
    }
    final moved = _with(changes);
    final known = {for (final v in _before) _key(v)};
    return _Placed(
      task: task,
      changes: changes,
      serveAt: serveAt,
      plan: moved,
      clashes: [
        for (final v in _clashing(setup.servingAt(serveAt), moved, live, now))
          if (v.taskIds.contains(task.id) ||
              (!known.contains(_key(v)) && v.taskIds.any(changes.containsKey)))
            v,
      ],
    );
  }

  /// When everything [t] waits on is done, [changes] made.
  int _freeAt(FeastTask t, Map<String, FeastTask> changes) {
    var at = 0;
    for (final id in t.after) {
      if (live.isTicked(id)) continue;
      final end = (changes[id] ?? plan.taskById(id))?.end ?? 0;
      if (end > at) at = end;
    }
    return at;
  }

  FeastPlan _with(Map<String, FeastTask> changes) => FeastPlan(
    tasks: [
      for (final t in plan.tasks) changes[t.id] ?? t,
      for (final t in changes.values)
        if (plan.taskById(t.id) == null) t,
    ],
  );

  /// Whether the list then has [t] after [above] and before [below]: at one
  /// time, the order is the list's own.
  bool _inOrder(
    Map<String, FeastTask> changes,
    FeastTask t,
    FeastStep? above,
    FeastStep? below,
  ) {
    final at = changes[t.id]!.start;
    if (at != above?.at && at != below?.at) return true;
    final ids = [for (final s in feastSteps(_with(changes))) s.id];
    final i = ids.indexOf(t.id);
    return (above == null || ids.indexOf(above.id) < i) &&
        (below == null ||
            changes.containsKey(below.task.id) ||
            i < ids.indexOf(below.id));
  }

  /// A clash in kitchen words, about the step that was changed.
  String _said(FeastViolation v, _Placed p) {
    final others = [
      for (final id in v.taskIds)
        if (id != p.task.id) ?p.plan.taskById(id),
    ];
    if (!v.taskIds.contains(p.task.id) || others.isEmpty) return v.message;
    final other = others.first;
    final named = '‘${other.label}’';
    return switch (v.rule) {
      FeastRule.stationDoubleBooked =>
        'No room there till ${formatClock(other.end)}: $named.',
      FeastRule.ovenTwoTemperatures =>
        'The oven is at ${switch (other.station) {
          OvenStation(:final tempC) => '$tempC°C',
          _ => 'another heat',
        }} till ${formatClock(other.end)}: $named.',
      FeastRule.tooManyHands =>
        'Not enough hands: $named is on till ${formatClock(other.end)}.',
      FeastRule.startsTooEarly => switch (v.taskIds.first == other.id) {
        true => 'It needs $named first, done at ${formatClock(other.end)}.',
        false => '$named is already on, and needs it first.',
      },
      FeastRule.waitsTooLong => switch (v.taskIds.first == other.id) {
        true => '$named would wait too long for it.',
        false => 'It would wait too long for $named.',
      },
      _ => v.message,
    };
  }
}

class _Placed {
  const _Placed({
    required this.task,
    required this.changes,
    required this.serveAt,
    required this.plan,
    required this.clashes,
  });

  final FeastTask task;
  final Map<String, FeastTask> changes;
  final int serveAt;
  final FeastPlan plan;
  final List<FeastViolation> clashes;
}

/// What clashes among the steps still to do.
List<FeastViolation> _clashing(
  FeastSetup setup,
  FeastPlan plan,
  FeastLive live,
  int? now,
) => feastClashesLeft(
  setup,
  plan,
  done: {
    for (final t in plan.tasks)
      if (live.isTicked(t.id)) t.id,
  },
);

String _key(FeastViolation v) => '${v.rule.name}:${v.taskIds.join(',')}';
