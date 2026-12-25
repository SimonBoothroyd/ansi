/// The rules every feast plan keeps. Pure Dart.
///
/// The model plans; this checks. A plan the model submits is held to the
/// kitchen and to how many are cooking, and every rule it breaks comes back
/// as a short message the model can act on. The same rules run after a
/// nudge, which can break them; the timeline shows those in amber.
library;

import 'dart:convert';

import 'package:meta/meta.dart';

import 'feast_clock.dart';
import 'feast_plan.dart';
import 'feast_setup.dart';

enum FeastRule {
  /// Two tasks share an id.
  duplicateId,

  /// A task names a dish the setup does not have.
  unknownDish,

  /// A dish has no task at all.
  dishWithoutTasks,

  /// A task waits on a task the plan does not have, or on itself.
  unknownDependency,

  /// The tasks' waits go round in a circle.
  dependencyCycle,

  /// A station names an oven, shelf or ring the kitchen does not have.
  unknownStation,

  /// A task starts before midnight of the feast's day.
  beforeTheDay,

  /// A task is still going at the serving time.
  notReadyByServing,

  /// A task starts before a task it waits on has finished.
  startsTooEarly,

  /// A task holds longer than its recipe's breakdown gives it.
  holdLoosened,

  /// A result waits longer than it holds.
  waitsTooLong,

  /// A hot dish comes off the heat before the table, beyond its own rest
  /// and finishing.
  offHeatTooLong,

  /// Dry prep still running once the heat is on.
  dryPrepAfterHeat,

  /// One oven is asked for two temperatures at once.
  ovenTwoTemperatures,

  /// Two tasks hold the same shelf or ring at once.
  stationDoubleBooked,

  /// More hands-on tasks at once than the feast has cooks.
  tooManyHands,

  /// A task cites no recipe work: no step, timer or line.
  taskUnsourced,

  /// Recipe work no task covers.
  notCovered,

  /// A recipe timer runs for less than its low end.
  timerCutShort,
}

@immutable
class FeastViolation {
  const FeastViolation(this.rule, this.message, {this.taskIds = const []});

  final FeastRule rule;

  /// What broke, in clock times and the tasks' own words.
  final String message;

  /// The tasks it concerns, in plan order.
  final List<String> taskIds;

  Map<String, Object?> toJson() => {
    'rule': rule.name,
    'message': message,
    if (taskIds.isNotEmpty) 'tasks': taskIds,
  };

  @override
  String toString() => message;
}

/// Every rule [plan] breaks against [setup], in the order of [FeastRule] and
/// then of the plan's tasks. An empty list is a plan that may be saved.
List<FeastViolation> checkFeast(FeastSetup setup, FeastPlan plan) {
  final out = <FeastViolation>[];
  final tasks = plan.tasks;
  final byId = <String, FeastTask>{};
  for (final t in tasks) {
    byId.putIfAbsent(t.id, () => t);
  }

  String name(FeastTask t) {
    final dish = setup.dishById(t.dish)?.title;
    return dish == null ? '"${t.label}"' : '"${t.label}" ($dish)';
  }

  String at(int minutes) => formatClock(minutes);

  // Identity and references.
  final seen = <String>{};
  for (final t in tasks) {
    if (!seen.add(t.id)) {
      out.add(
        FeastViolation(
          FeastRule.duplicateId,
          'Two tasks share the id "${t.id}". Every task needs its own.',
          taskIds: [t.id],
        ),
      );
    }
  }
  for (final t in tasks) {
    if (setup.dishById(t.dish) == null) {
      out.add(
        FeastViolation(
          FeastRule.unknownDish,
          '"${t.label}" belongs to dish "${t.dish}", which is not on the '
          'menu.',
          taskIds: [t.id],
        ),
      );
    }
  }
  for (final d in setup.dishes) {
    if (!tasks.any((t) => t.dish == d.id)) {
      out.add(
        FeastViolation(
          FeastRule.dishWithoutTasks,
          '${d.title} has no tasks. Every dish on the menu needs a way to '
          'the table.',
        ),
      );
    }
  }
  for (final t in tasks) {
    for (final dep in t.after) {
      if (dep == t.id) {
        out.add(
          FeastViolation(
            FeastRule.unknownDependency,
            '${name(t)} waits on itself.',
            taskIds: [t.id],
          ),
        );
      } else if (!byId.containsKey(dep)) {
        out.add(
          FeastViolation(
            FeastRule.unknownDependency,
            '${name(t)} waits on "$dep", which is not a task in the plan.',
            taskIds: [t.id],
          ),
        );
      }
    }
  }
  final cycle = _findCycle(tasks, byId);
  if (cycle != null) {
    out.add(
      FeastViolation(
        FeastRule.dependencyCycle,
        'These tasks wait on each other in a circle: '
        '${cycle.map((id) => name(byId[id]!)).join(' → ')}.',
        taskIds: cycle,
      ),
    );
  }
  for (final t in tasks) {
    switch (t.station) {
      case OvenStation(:final ovenId, :final shelf):
        final oven = setup.kitchen.ovenById(ovenId);
        if (oven == null) {
          out.add(
            FeastViolation(
              FeastRule.unknownStation,
              '${name(t)} uses oven "$ovenId", which this kitchen does not '
              'have.',
              taskIds: [t.id],
            ),
          );
        } else if (shelf > oven.shelves) {
          out.add(
            FeastViolation(
              FeastRule.unknownStation,
              '${name(t)} uses shelf $shelf of ${oven.name}, which has '
              '${oven.shelves}.',
              taskIds: [t.id],
            ),
          );
        }
      case HobStation(:final ring):
        if (ring > setup.kitchen.hobRings) {
          out.add(
            FeastViolation(
              FeastRule.unknownStation,
              '${name(t)} uses hob ring $ring. This kitchen has '
              '${setup.kitchen.hobRings}.',
              taskIds: [t.id],
            ),
          );
        }
      case null:
        break;
    }
  }

  // The day and the table.
  for (final t in tasks) {
    if (t.start < 0) {
      out.add(
        FeastViolation(
          FeastRule.beforeTheDay,
          '${name(t)} starts before the day begins. Everything is cooked '
          'on the day.',
          taskIds: [t.id],
        ),
      );
    }
  }
  for (final t in tasks) {
    if (t.end > setup.serveAt) {
      out.add(
        FeastViolation(
          FeastRule.notReadyByServing,
          '${name(t)} runs ${at(t.start)}–${at(t.end)}, past serving at '
          '${at(setup.serveAt)}.',
          taskIds: [t.id],
        ),
      );
    }
  }

  // Order and waiting.
  for (final t in tasks) {
    for (final depId in t.after) {
      final dep = byId[depId];
      if (dep == null || dep.id == t.id) continue;
      if (t.start < dep.end) {
        out.add(
          FeastViolation(
            FeastRule.startsTooEarly,
            '${name(t)} starts at ${at(t.start)}, but ${name(dep)} only '
            'finishes at ${at(dep.end)}.',
            taskIds: [dep.id, t.id],
          ),
        );
      }
    }
  }
  final followers = <String, List<FeastTask>>{};
  for (final t in tasks) {
    for (final depId in t.after) {
      (followers[depId] ??= []).add(t);
    }
  }
  // A hold is the recipe's: the breakdown's figure bounds the plan's, and
  // the waits are held to the tighter of the two.
  final limits = {for (final t in tasks) t.id: _holdLimit(t, setup)};
  for (final t in tasks) {
    final limit = limits[t.id];
    if (limit == null) continue;
    final given = t.holdsMinutes;
    if (given != null && given <= limit.minutes) continue;
    final plan = given == null
        ? 'waits as long as it likes'
        : 'holds $given min';
    final recipe = limit.exact
        ? 'its recipe gives it ${limit.minutes} min'
        : 'the recipe tasks it covers hold at most ${limit.minutes} min';
    out.add(
      FeastViolation(
        FeastRule.holdLoosened,
        '${name(t)} $plan in the plan, but $recipe. A plan may shorten a '
        'hold, never lengthen it.',
        taskIds: [t.id],
      ),
    );
  }
  for (final t in tasks) {
    final limit = limits[t.id]?.minutes;
    final given = t.holdsMinutes;
    final holds = given == null
        ? limit
        : limit == null || given <= limit
        ? given
        : limit;
    if (holds == null) continue;
    final next = followers[t.id];
    if (next == null || next.isEmpty) {
      final wait = setup.serveAt - t.end;
      if (wait > holds) {
        out.add(
          FeastViolation(
            FeastRule.waitsTooLong,
            '${name(t)} is done at ${at(t.end)} and waits $wait min for the '
            'table at ${at(setup.serveAt)}. It holds $holds.',
            taskIds: [t.id],
          ),
        );
      }
    } else {
      for (final n in next) {
        final wait = n.start - t.end;
        if (wait > holds) {
          out.add(
            FeastViolation(
              FeastRule.waitsTooLong,
              '${name(t)} is done at ${at(t.end)} and waits $wait min for '
              '${name(n)} at ${at(n.start)}. It holds $holds.',
              taskIds: [t.id, n.id],
            ),
          );
        }
      }
    }
  }

  // Every hot dish comes off the heat at the table: nothing is cooked early
  // to wait. Only the dish's own work after the heat (its recipe's rest, a
  // mash, a turn-out) stands between them.
  for (final d in setup.dishes) {
    FeastTask? last;
    for (final t in tasks) {
      if (t.dish != d.id || !t.isHeated) continue;
      if (last == null || t.end > last.end) last = t;
    }
    if (last == null) continue;
    final after = _afterWork(last, followers);
    final gap = setup.serveAt - last.end - after;
    if (gap <= 0) continue;
    final then = after == 0
        ? ''
        : ', and what follows it in the dish takes $after min';
    out.add(
      FeastViolation(
        FeastRule.offHeatTooLong,
        '${name(last)} comes off the heat at ${at(last.end)}, '
        '${setup.serveAt - last.end} min before serving at '
        '${at(setup.serveAt)}$then. Every hot dish comes off the heat at '
        'serving, after only its own rest and finishing.',
        taskIds: [last.id],
      ),
    );
  }

  // Dry prep first: the cook is never on the clock with ingredients still to
  // get ready. Making a component is not prep: it comes when its dish wants
  // it.
  final heat = _firstHeat(tasks);
  if (heat != null) {
    for (final t in tasks) {
      if (t.end <= heat.start || !_heldToPrepFirst(t, byId, setup)) continue;
      out.add(
        FeastViolation(
          FeastRule.dryPrepAfterHeat,
          '${name(t)} runs ${at(t.start)}–${at(t.end)}, but ${name(heat)} '
          'puts the heat on at ${at(heat.start)}, and all dry prep is done '
          'before the heat goes on.',
          taskIds: tasks.indexOf(t) < tasks.indexOf(heat)
              ? [t.id, heat.id]
              : [heat.id, t.id],
        ),
      );
    }
  }

  // The kitchen and the hands.
  for (var i = 0; i < tasks.length; i++) {
    final a = tasks[i];
    for (var j = i + 1; j < tasks.length; j++) {
      final b = tasks[j];
      if (!a.overlaps(b)) continue;
      final from = at(a.start > b.start ? a.start : b.start);
      final sa = a.station;
      final sb = b.station;
      if (sa is OvenStation &&
          sb is OvenStation &&
          sa.ovenId == sb.ovenId &&
          sa.tempC != sb.tempC) {
        final oven = setup.kitchen.ovenById(sa.ovenId)?.name ?? sa.ovenId;
        out.add(
          FeastViolation(
            FeastRule.ovenTwoTemperatures,
            '${_capitalised(oven)} is at ${sa.tempC}°C for ${name(a)} and '
            '${sb.tempC}°C for '
            '${name(b)} at $from. An oven has one temperature.',
            taskIds: [a.id, b.id],
          ),
        );
      }
    }
  }
  for (var i = 0; i < tasks.length; i++) {
    final a = tasks[i];
    for (var j = i + 1; j < tasks.length; j++) {
      final b = tasks[j];
      if (!a.overlaps(b)) continue;
      final from = at(a.start > b.start ? a.start : b.start);
      final slot = _sameSlot(a.station, b.station, setup);
      if (slot != null) {
        out.add(
          FeastViolation(
            FeastRule.stationDoubleBooked,
            '${name(a)} and ${name(b)} both need $slot at $from.',
            taskIds: [a.id, b.id],
          ),
        );
      }
    }
  }
  // Nobody's hands are named: whoever is free takes the next job, so the only
  // limit is how many jobs need hands at once. Crowding can only begin when
  // a job starts, so each start is a moment to count.
  final hands = [
    for (final t in tasks)
      if (t.kind == FeastTaskKind.hands && t.minutes > 0) t,
  ];
  final starts = {for (final t in hands) t.start}.toList()..sort();
  for (final s in starts) {
    final busy = [
      for (final t in hands)
        if (t.start <= s && s < t.end) t,
    ];
    if (busy.length <= setup.cooks) continue;
    final cooks = setup.cooks == 1
        ? 'there is 1 cook'
        : 'there are ${setup.cooks} cooks';
    out.add(
      FeastViolation(
        FeastRule.tooManyHands,
        '${_list([for (final t in busy) name(t)])} '
        '${busy.length == 2 ? 'both' : 'all'} need hands at ${at(s)}, but '
        '$cooks.',
        taskIds: [for (final t in busy) t.id],
      ),
    );
  }

  // The recipes' work. Every task cites what it came from: an uncited one
  // loses its link to its recipe.
  for (final t in tasks) {
    if (t.sources.isEmpty) {
      out.add(
        FeastViolation(
          FeastRule.taskUnsourced,
          '${name(t)} cites no recipe work: give it the step, timer or line '
          'it comes from.',
          taskIds: [t.id],
        ),
      );
    }
  }
  final covered = {for (final t in tasks) ...t.sources};
  final missing = setup.requiredSources.difference(covered).toList()..sort();
  for (final ref in missing) {
    out.add(
      FeastViolation(
        FeastRule.notCovered,
        'No task covers $ref. Every step, timer and prepared line needs one.',
      ),
    );
  }
  for (final key in setup.timers.keys.toList()..sort()) {
    final ref = 'timer:$key';
    final covering = [
      for (final t in tasks)
        if (t.sources.contains(ref)) t,
    ];
    if (covering.isEmpty) continue;
    // A dish moved off its recipe's oven figure cooks as long as the cook
    // says, shorter or longer: only at the recipe's own figure is the
    // timer's low end the least it runs.
    if (covering.any((t) => _movedOffRecipe(t, setup))) continue;
    final low = setup.timers[key]!.lowSeconds;
    final given = _minutesRunning(covering);
    if (given * 60 >= low) continue;
    final ids = [for (final t in covering) t.id];
    out.add(
      FeastViolation(
        FeastRule.timerCutShort,
        covering.length == 1
            ? '${name(covering.single)} runs $given min, but the recipe '
                  'gives $ref at least ${_length(low)}.'
            : '${_names(covering, setup)} run $ref for $given min between '
                  'them, but the recipe gives it at least ${_length(low)}.',
        taskIds: ids,
      ),
    );
  }

  final order = {for (final (i, t) in tasks.indexed) t.id: i};
  int firstTask(FeastViolation v) => v.taskIds.isEmpty
      ? -1
      : v.taskIds.map((id) => order[id] ?? -1).reduce((a, b) => a < b ? a : b);
  final indexed = out.indexed.toList()
    ..sort((x, y) {
      final byRule = x.$2.rule.index.compareTo(y.$2.rule.index);
      if (byRule != 0) return byRule;
      final byTask = firstTask(x.$2).compareTo(firstTask(y.$2));
      return byTask != 0 ? byTask : x.$1.compareTo(y.$1);
    });
  return [for (final (_, v) in indexed) v];
}

/// The rules a shift can still break for work to come. The table is left out:
/// a plan moved on purpose lands early or late by as much, and says so.
const _shiftRules = {
  FeastRule.startsTooEarly,
  FeastRule.waitsTooLong,
  FeastRule.ovenTwoTemperatures,
  FeastRule.stationDoubleBooked,
  FeastRule.tooManyHands,
};

/// What clashes in a plan the kitchen has moved, among the jobs still to do:
/// nothing about a job in [done] (ticked, or cooked by itself and over), and
/// nothing about when dinner lands.
List<FeastViolation> feastClashesLeft(
  FeastSetup setup,
  FeastPlan plan, {
  required Set<String> done,
}) => [
  for (final v in checkFeast(
    setup,
    FeastPlan(
      tasks: [
        for (final t in plan.tasks)
          if (!done.contains(t.id)) t,
      ],
    ),
  ))
    // A wait that names one job is its wait for the table.
    if (_shiftRules.contains(v.rule) && v.taskIds.length > 1) v,
];

/// The minutes of a dish's own work after [heat]: the longest chain of the
/// tasks of its dish that wait on it, directly or through each other, that
/// are hands-on or on a recipe timer (a rest, a mash, a turn-out). A passive
/// task with no timer is waiting, and counts for nothing.
int _afterWork(FeastTask heat, Map<String, List<FeastTask>> followers) {
  final memo = <String, int>{};
  final visiting = <String>{};
  int longest(FeastTask t) {
    final known = memo[t.id];
    if (known != null) return known;
    if (!visiting.add(t.id)) return 0;
    var best = 0;
    for (final n in followers[t.id] ?? const <FeastTask>[]) {
      if (n.dish != heat.dish) continue;
      final timed =
          n.timer != null || n.sources.any((s) => s.startsWith('timer:'));
      final counts = n.kind == FeastTaskKind.hands || timed ? n.minutes : 0;
      final through = counts + longest(n);
      if (through > best) best = through;
    }
    visiting.remove(t.id);
    return memo[t.id] = best;
  }

  return longest(heat);
}

/// The clashes of one stretch of the day: what the cook decides, gathered so
/// that one question settles them all.
@immutable
class FeastClashStretch {
  const FeastClashStretch({
    required this.from,
    required this.to,
    required this.on,
    required this.taskIds,
    required this.violations,
  });

  /// Minutes since midnight: the earliest start and the latest end of its
  /// clashes.
  final int from;
  final int to;

  /// What it is on: `oven`, `hob`, `hands`, `timing`, or `mixed` when
  /// clashes on different things share a task.
  final String on;

  /// The tasks its clashes name, in plan order.
  final List<String> taskIds;

  /// Its clashes, as indexes into the violations it was gathered from.
  final List<int> violations;

  Map<String, Object?> toJson() => {
    'when': '${formatClock(from)}–${formatClock(to)}',
    'on': on,
    'tasks': taskIds,
    'violations': violations,
  };
}

/// The clashes among [violations] (one oven at two temperatures, a shelf or
/// ring wanted twice, too many hands, a wait past a hold) gathered into
/// stretches of the day, earliest first.
///
/// Each clash spans its tasks' times (a wait, from the result's end to what
/// it waits for). Two clashes on the same thing (one oven, the hob, the
/// hands) are one stretch when their spans overlap or touch, directly or
/// through clashes between them; clashes that share a task are one stretch
/// whatever they are on. Every other rule is the plan's to fix, not the
/// cook's, and gathers into none.
List<FeastClashStretch> feastClashStretches(
  FeastSetup setup,
  FeastPlan plan,
  List<FeastViolation> violations,
) {
  final byId = <String, FeastTask>{};
  for (final t in plan.tasks) {
    byId.putIfAbsent(t.id, () => t);
  }
  final clashes = <({int index, String thing, int from, int to})>[];
  for (final (i, v) in violations.indexed) {
    final named = [for (final id in v.taskIds) ?byId[id]];
    if (named.isEmpty) continue;
    final thing = _clashThing(v.rule, named.first.station);
    if (thing == null) continue;
    final int from;
    final int to;
    if (v.rule == FeastRule.waitsTooLong) {
      from = named.first.end;
      to = named.length > 1 ? named[1].start : setup.serveAt;
    } else {
      from = named.map((t) => t.start).reduce((a, b) => a < b ? a : b);
      to = named.map((t) => t.end).reduce((a, b) => a > b ? a : b);
    }
    clashes.add((index: i, thing: thing, from: from, to: to));
  }

  // Union-find over the clashes.
  final parent = [for (var i = 0; i < clashes.length; i++) i];
  int root(int i) {
    var at = i;
    while (parent[at] != at) {
      at = parent[at] = parent[parent[at]];
    }
    return at;
  }

  void join(int a, int b) {
    final ra = root(a);
    final rb = root(b);
    if (ra != rb) parent[rb > ra ? rb : ra] = rb > ra ? ra : rb;
  }

  Set<String> tasksOf(int i) => violations[clashes[i].index].taskIds.toSet();
  for (var a = 0; a < clashes.length; a++) {
    for (var b = a + 1; b < clashes.length; b++) {
      final x = clashes[a];
      final y = clashes[b];
      final touch = x.from <= y.to && y.from <= x.to;
      if ((x.thing == y.thing && touch) ||
          tasksOf(a).intersection(tasksOf(b)).isNotEmpty) {
        join(a, b);
      }
    }
  }

  final groups = <int, List<int>>{};
  for (var i = 0; i < clashes.length; i++) {
    (groups[root(i)] ??= []).add(i);
  }
  final order = {for (final (i, t) in plan.tasks.indexed) t.id: i};
  final stretches = [
    for (final members in groups.values)
      () {
        final things = {
          for (final m in members) clashes[m].thing.split(':').first,
        };
        final ids = {
          for (final m in members) ...violations[clashes[m].index].taskIds,
        }.toList()..sort((a, b) => (order[a] ?? 0).compareTo(order[b] ?? 0));
        return FeastClashStretch(
          from: members
              .map((m) => clashes[m].from)
              .reduce((a, b) => a < b ? a : b),
          to: members.map((m) => clashes[m].to).reduce((a, b) => a > b ? a : b),
          on: things.length == 1 ? things.single : 'mixed',
          taskIds: ids,
          violations: [for (final m in members) clashes[m].index]..sort(),
        );
      }(),
  ];
  const rank = ['oven', 'hob', 'hands', 'timing', 'mixed'];
  stretches.sort((a, b) {
    final byFrom = a.from.compareTo(b.from);
    if (byFrom != 0) return byFrom;
    final byTo = a.to.compareTo(b.to);
    if (byTo != 0) return byTo;
    return rank.indexOf(a.on).compareTo(rank.indexOf(b.on));
  });
  return stretches;
}

/// What a clash of [rule] is on, or `null` for a rule that is the plan's to
/// fix: `oven:<id>` or `hob` for a station, `hands`, `timing` for a wait.
String? _clashThing(FeastRule rule, FeastStation? station) => switch (rule) {
  FeastRule.ovenTwoTemperatures ||
  FeastRule.stationDoubleBooked => switch (station) {
    OvenStation(:final ovenId) => 'oven:$ovenId',
    _ => 'hob',
  },
  FeastRule.tooManyHands => 'hands',
  FeastRule.waitsTooLong => 'timing',
  FeastRule.duplicateId ||
  FeastRule.unknownDish ||
  FeastRule.dishWithoutTasks ||
  FeastRule.unknownDependency ||
  FeastRule.dependencyCycle ||
  FeastRule.unknownStation ||
  FeastRule.beforeTheDay ||
  FeastRule.notReadyByServing ||
  FeastRule.startsTooEarly ||
  FeastRule.holdLoosened ||
  FeastRule.offHeatTooLong ||
  FeastRule.dryPrepAfterHeat ||
  FeastRule.taskUnsourced ||
  FeastRule.notCovered ||
  FeastRule.timerCutShort => null,
};

/// The heated task that starts first (the earlier in the plan on a tie), or
/// `null` when nothing is heated.
FeastTask? _firstHeat(List<FeastTask> tasks) {
  FeastTask? first;
  for (final t in tasks) {
    if (!t.isHeated) continue;
    if (first == null || t.start < first.start) first = t;
  }
  return first;
}

/// Dry prep the rule holds: a prep task (see [_isPrep]) that is hands-on at
/// no station and waits only on other such tasks, directly or through what
/// they wait on. Prep that waits on something cooking, resting or chilling
/// comes when that is ready (seeding a chilled salad just before serving),
/// and prep that waits on a component being made comes after it, when the
/// component's dish wants it.
bool _heldToPrepFirst(
  FeastTask t,
  Map<String, FeastTask> byId,
  FeastSetup setup,
) {
  bool prepAtTheBoard(FeastTask t) =>
      t.kind == FeastTaskKind.hands && t.station == null && _isPrep(t, setup);
  if (!prepAtTheBoard(t)) return false;
  final seen = <String>{t.id};
  final queue = [...t.after];
  while (queue.isNotEmpty) {
    final dep = byId[queue.removeLast()];
    if (dep == null || !seen.add(dep.id)) continue;
    if (!prepAtTheBoard(dep)) return false;
    queue.addAll(dep.after);
  }
  return true;
}

/// Dry prep: getting ingredients or equipment ready (measuring, chopping,
/// peeling, grating, beating an egg, greasing a tin), not making or
/// combining a component (a batter, a mix, a sauce).
///
/// A task citing only line notes the recipes count as work (*finely
/// chopped*, *peeled*) is prep, whatever its breakdown says. Any other is
/// prep when every breakdown task it covers is marked so: a merge of prep
/// and a component is not. A setup without breakdown marks has only the
/// line notes.
bool _isPrep(FeastTask t, FeastSetup setup) {
  if (t.sources.isNotEmpty &&
      t.sources.every(
        (s) => s.startsWith('line:') && setup.requiredSources.contains(s),
      )) {
    return true;
  }
  final covered = _breakdownTasks(t, setup).tasks;
  return covered.isNotEmpty && covered.every((h) => h.prep);
}

/// The breakdown tasks [t] covers, and whether it keeps one's id.
///
/// A task that keeps a breakdown task's id covers that task. One with an id
/// of its own (a merge, a split, a rename) covers every breakdown task whose
/// every ref it cites. Keying by ref alone would not do: a step often holds
/// several jobs, split into tasks whose holds and marks differ, so one would
/// speak for them all.
({List<FeastHold> tasks, bool exact}) _breakdownTasks(
  FeastTask t,
  FeastSetup setup,
) {
  final own = setup.holds[t.id];
  if (own != null) return (tasks: [own], exact: true);
  return (
    tasks: [
      for (final h in setup.holds.values)
        if (h.sources.isNotEmpty && t.sources.containsAll(h.sources)) h,
    ],
    exact: false,
  );
}

/// Whether [t] is in an oven at a figure its recipe does not give it: the
/// breakdown tasks it covers name an oven figure, and its station's is none
/// of them. A task whose breakdown names no figure (or a setup from before
/// the figures) is not moved.
bool _movedOffRecipe(FeastTask t, FeastSetup setup) {
  final station = t.station;
  if (station is! OvenStation) return false;
  final set = station.tempC;
  final figures = {
    for (final h in _breakdownTasks(t, setup).tasks)
      if (h.tempC != null) h.tempC!,
  };
  return figures.isNotEmpty && !figures.contains(set);
}

/// The longest [t]'s result may hold by its recipe's breakdown, or `null`
/// when the breakdown sets no limit (or the setup has no breakdown holds):
/// the loosest of the breakdown tasks it covers, since a merge's result
/// holds no longer than the longest of what it merged.
({int minutes, bool exact})? _holdLimit(FeastTask t, FeastSetup setup) {
  final (:tasks, :exact) = _breakdownTasks(t, setup);
  int? loosest;
  for (final h in tasks) {
    final m = h.minutes;
    if (m == null) return null;
    if (loosest == null || m > loosest) loosest = m;
  }
  return loosest == null ? null : (minutes: loosest, exact: exact);
}

/// The minutes in which at least one of [tasks] is running. A gap between
/// them and a zero-minute task add nothing, so no split of a timer can be
/// longer on paper than in the kitchen.
int _minutesRunning(List<FeastTask> tasks) {
  final spans = [for (final t in tasks) (t.start, t.end)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  var total = 0;
  int? from;
  int? to;
  for (final (start, end) in spans) {
    if (to == null || start > to) {
      if (from != null) total += to! - from;
      from = start;
      to = end;
    } else if (end > to) {
      to = end;
    }
  }
  if (from != null) total += to! - from;
  return total;
}

/// `20 min`, or `90 s` for a timer that is not whole minutes.
String _length(int seconds) =>
    seconds % 60 == 0 ? '${seconds ~/ 60} min' : '$seconds s';

/// `"Whisk" and "Bake" (Yorkshires)`: the tasks' words, then their dishes.
String _names(List<FeastTask> tasks, FeastSetup setup) {
  final words = _list([for (final t in tasks) '"${t.label}"']);
  final dishes = {
    for (final t in tasks) setup.dishById(t.dish)?.title ?? t.dish,
  };
  return '$words (${dishes.join(', ')})';
}

/// `a`, `a and b`, `a, b and c`.
String _list(List<String> items) => items.length == 1
    ? items.single
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

String _capitalised(String words) =>
    words.isEmpty ? words : '${words[0].toUpperCase()}${words.substring(1)}';

/// The words for the slot two stations share, or `null` when they share
/// none.
String? _sameSlot(FeastStation? a, FeastStation? b, FeastSetup setup) {
  if (a is OvenStation &&
      b is OvenStation &&
      a.ovenId == b.ovenId &&
      a.shelf == b.shelf) {
    final oven = setup.kitchen.ovenById(a.ovenId)?.name ?? a.ovenId;
    return 'shelf ${a.shelf} of $oven';
  }
  if (a is HobStation && b is HobStation && a.ring == b.ring) {
    return 'hob ring ${a.ring}';
  }
  return null;
}

/// The ids of one circle of waits, in order, or `null` when there is none.
List<String>? _findCycle(List<FeastTask> tasks, Map<String, FeastTask> byId) {
  const visiting = 1;
  const done = 2;
  final state = <String, int>{};
  final path = <String>[];

  List<String>? visit(String id) {
    state[id] = visiting;
    path.add(id);
    for (final dep in byId[id]!.after) {
      if (dep == id || !byId.containsKey(dep)) continue;
      if (state[dep] == visiting) {
        return [...path.sublist(path.indexOf(dep)), dep];
      }
      if (state[dep] == null) {
        final found = visit(dep);
        if (found != null) return found;
      }
    }
    path.removeLast();
    state[id] = done;
    return null;
  }

  for (final t in tasks) {
    if (state[t.id] == null) {
      final found = visit(t.id);
      if (found != null) return found;
    }
  }
  return null;
}

/// The `feast_check` command's whole job, as a function: [input] is
/// `{"setup": …, "plan": …}` as JSON.
///
/// Exit 0 with `ok` for a plan that passes; exit 1 with one violation per
/// line (or, with [asJson], `{violations, clashes}`, the clashes gathered
/// into stretches by [feastClashStretches]) for one that does not; exit 2
/// when the input is not a setup and a plan.
({int exitCode, String output}) feastCheckReport(
  String input, {
  bool asJson = false,
}) {
  final FeastSetup setup;
  final FeastPlan plan;
  try {
    final decoded = jsonDecode(input);
    if (decoded is! Map) {
      throw const FormatException('expected {"setup": …, "plan": …}');
    }
    setup = FeastSetup.fromJson(decoded['setup']);
    plan = FeastPlan.fromJson(decoded['plan']);
  } on FormatException catch (e) {
    return asJson
        ? (exitCode: 2, output: jsonEncode({'error': e.message}))
        : (exitCode: 2, output: 'invalid: ${e.message}');
  }
  final violations = checkFeast(setup, plan);
  if (asJson) {
    return (
      exitCode: violations.isEmpty ? 0 : 1,
      output: const JsonEncoder.withIndent('  ').convert({
        'violations': [for (final v in violations) v.toJson()],
        'clashes': [
          for (final c in feastClashStretches(setup, plan, violations))
            c.toJson(),
        ],
      }),
    );
  }
  return violations.isEmpty
      ? (exitCode: 0, output: 'ok')
      : (exitCode: 1, output: violations.map((v) => v.message).join('\n'));
}
