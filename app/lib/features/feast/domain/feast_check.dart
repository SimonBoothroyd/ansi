/// The rules every feast plan keeps. Pure Dart.
///
/// The model plans; this checks. A plan the model submits is held to the
/// kitchen and the cooks the cook described, and every rule it breaks comes
/// back as a short message the model can act on. The same rules run after a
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

  /// A hands-on task names no cook, or one the setup does not have.
  unknownCook,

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

  /// Dry prep still running once the heat is on.
  dryPrepAfterHeat,

  /// One oven is asked for two temperatures at once.
  ovenTwoTemperatures,

  /// Two tasks hold the same shelf or ring at once.
  stationDoubleBooked,

  /// A cook has two hands-on tasks at once.
  cookDoubleBooked,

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
    if (t.kind != FeastTaskKind.hands) continue;
    final cook = t.cook;
    if (cook == null) {
      out.add(
        FeastViolation(
          FeastRule.unknownCook,
          '${name(t)} is hands-on but names no cook.',
          taskIds: [t.id],
        ),
      );
    } else if (setup.cookById(cook) == null) {
      out.add(
        FeastViolation(
          FeastRule.unknownCook,
          '${name(t)} is given to "$cook", who is not one of the cooks.',
          taskIds: [t.id],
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
  for (var i = 0; i < tasks.length; i++) {
    final a = tasks[i];
    if (a.kind != FeastTaskKind.hands || a.cook == null) continue;
    for (var j = i + 1; j < tasks.length; j++) {
      final b = tasks[j];
      if (b.kind != FeastTaskKind.hands || b.cook != a.cook) continue;
      if (!a.overlaps(b)) continue;
      final cook = setup.cookById(a.cook!)?.name ?? a.cook!;
      final from = at(a.start > b.start ? a.start : b.start);
      out.add(
        FeastViolation(
          FeastRule.cookDoubleBooked,
          '$cook has ${name(a)} and ${name(b)} at once, from $from.',
          taskIds: [a.id, b.id],
        ),
      );
    }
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

/// An oven warming up: a passive oven task that waits on nothing. It puts
/// no food on the clock, so it may run during the dry prep.
bool _isPreheat(FeastTask t) =>
    t.kind == FeastTaskKind.passive &&
    t.station is OvenStation &&
    t.after.isEmpty;

/// A task on the oven or the hob, other than a preheat.
bool _isHeated(FeastTask t) => t.station != null && !_isPreheat(t);

/// The heated task that starts first (the earlier in the plan on a tie), or
/// `null` when nothing is heated.
FeastTask? _firstHeat(List<FeastTask> tasks) {
  FeastTask? first;
  for (final t in tasks) {
    if (!_isHeated(t)) continue;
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
  final labels = [for (final t in tasks) '"${t.label}"'];
  final words = labels.length == 1
      ? labels.single
      : '${labels.sublist(0, labels.length - 1).join(', ')} and '
            '${labels.last}';
  final dishes = {
    for (final t in tasks) setup.dishById(t.dish)?.title ?? t.dish,
  };
  return '$words (${dishes.join(', ')})';
}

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
/// line (or a JSON list with [asJson]) for one that does not; exit 2 when the
/// input is not a setup and a plan.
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
      output: const JsonEncoder.withIndent(
        '  ',
      ).convert([for (final v in violations) v.toJson()]),
    );
  }
  return violations.isEmpty
      ? (exitCode: 0, output: 'ok')
      : (exitCode: 1, output: violations.map((v) => v.message).join('\n'));
}
