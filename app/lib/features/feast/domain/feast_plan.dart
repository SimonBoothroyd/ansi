/// A feast's plan: every task of every dish, on clock times, in a lane.
/// Pure Dart.
///
/// The model writes the plan; [checkFeast] holds it to the kitchen and the
/// number of cooks. A task is either **hands-on** (it takes a pair of hands
/// for its whole length, whoever's they are) or **passive** (it cooks or
/// waits on its own, usually under a timer). Either may hold a station — an
/// oven shelf at a temperature, or a hob ring — for its whole length. No
/// task names a cook: a `cook` in a plan is ignored.
library;

import 'package:meta/meta.dart';

import 'feast_check.dart' show checkFeast;
import 'feast_clock.dart';
import 'feast_json.dart';
import 'feast_setup.dart' show FeastTimer;

export 'feast_setup.dart' show FeastTimer;

enum FeastTaskKind {
  /// Takes a pair of hands for its whole length.
  hands,

  /// Cooks or waits by itself; nobody's hands are on it.
  passive,
}

/// Where a task happens, when it needs a place.
@immutable
sealed class FeastStation {
  const FeastStation();

  factory FeastStation.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    if (map.containsKey('oven')) {
      return OvenStation(
        ovenId: readString(map, 'oven', path),
        shelf: readPositiveInt(map, 'shelf', path),
        tempC: readPositiveInt(map, 'temp_c', path),
      );
    }
    if (map.containsKey('hob')) {
      return HobStation(ring: readPositiveInt(map, 'hob', path));
    }
    throw FormatException('$path: expected "oven" or "hob"');
  }

  Map<String, Object?> toJson();
}

/// A shelf of an oven, at a temperature, for the task's whole length.
@immutable
final class OvenStation extends FeastStation {
  const OvenStation({
    required this.ovenId,
    required this.shelf,
    required this.tempC,
  });

  final String ovenId;

  /// Counted from 1, top down.
  final int shelf;
  final int tempC;

  @override
  Map<String, Object?> toJson() => {
    'oven': ovenId,
    'shelf': shelf,
    'temp_c': tempC,
  };

  @override
  bool operator ==(Object other) =>
      other is OvenStation &&
      other.ovenId == ovenId &&
      other.shelf == shelf &&
      other.tempC == tempC;

  @override
  int get hashCode => Object.hash(ovenId, shelf, tempC);
}

/// A hob ring, for the task's whole length.
@immutable
final class HobStation extends FeastStation {
  const HobStation({required this.ring});

  /// Counted from 1.
  final int ring;

  @override
  Map<String, Object?> toJson() => {'hob': ring};

  @override
  bool operator ==(Object other) => other is HobStation && other.ring == ring;

  @override
  int get hashCode => ring.hashCode;
}

@immutable
class FeastTask {
  const FeastTask({
    required this.id,
    required this.dish,
    required this.label,
    required this.kind,
    required this.start,
    required this.minutes,
    this.station,
    this.after = const [],
    this.holdsMinutes,
    this.sources = const {},
    this.timer,
  });

  factory FeastTask.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    final kindText = readString(map, 'kind', path);
    final kind = switch (kindText) {
      'hands' => FeastTaskKind.hands,
      'passive' => FeastTaskKind.passive,
      _ => throw FormatException(
        '$path.kind: expected "hands" or "passive", got "$kindText"',
      ),
    };
    return FeastTask(
      id: readString(map, 'id', path),
      dish: readString(map, 'dish', path),
      label: readString(map, 'label', path),
      kind: kind,
      start: readClock(map, 'start', path),
      minutes: readNonNegativeInt(map, 'minutes', path),
      station: map['station'] == null
          ? null
          : FeastStation.fromJson(map['station'], '$path.station'),
      after: map['after'] == null
          ? const []
          : readStringList(map, 'after', path),
      holdsMinutes: map['holds_minutes'] == null
          ? null
          : readNonNegativeInt(map, 'holds_minutes', path),
      sources: map['sources'] == null
          ? const {}
          : readStringList(map, 'sources', path).toSet(),
      timer: map['timer'] == null
          ? null
          : FeastTimer.fromJson(map['timer'], '$path.timer'),
    );
  }

  final String id;

  /// The id of the dish it belongs to, from the setup's dishes.
  final String dish;

  /// What the cook reads: *Drain, rough up, into the hot fat*.
  final String label;
  final FeastTaskKind kind;

  /// Minutes since the feast day's midnight.
  final int start;
  final int minutes;

  final FeastStation? station;

  /// The tasks that must have finished before this one starts.
  final List<String> after;

  /// How long its result can wait for whatever comes next — the tasks that
  /// follow it, or the table when none does. `null` waits as long as it
  /// likes; `0` is a Yorkshire pudding.
  final int? holdsMinutes;

  /// The recipe work it covers: `step:<key>`, `timer:<key>`, `line:<id>`.
  final Set<String> sources;
  final FeastTimer? timer;

  int get end => start + minutes;

  bool overlaps(FeastTask other) => start < other.end && other.start < end;

  /// Whether it only warms the oven: a passive oven job that waits on
  /// nothing, has no timer and covers no recipe line. An oven job with a
  /// timer, or one that covers a line, is cooking; so is one that waits on
  /// something, which is what went in after it.
  ///
  /// A warm-up puts no food on the heat: the dry prep may run beside it, and
  /// it is not the first pan on. The checker and the timeline both read
  /// [isHeated], so the two never disagree.
  bool get isWarmUp =>
      kind == FeastTaskKind.passive &&
      station is OvenStation &&
      after.isEmpty &&
      timer == null &&
      !sources.any((s) => s.startsWith('timer:') || s.startsWith('line:'));

  /// Whether it puts food on the heat: any oven or hob job but a warm-up.
  bool get isHeated => station != null && !isWarmUp;

  /// Whether it is one of the plan's timers: on a recipe timer, or cooking
  /// or waiting by itself with no place on the stove (resting, cooling). It
  /// is in the Timers, starts itself on the day, and rings at its end.
  bool get rings =>
      timer != null || (kind == FeastTaskKind.passive && station == null);

  /// This task [extra] minutes longer, its start unmoved: *+1 min*.
  FeastTask lengthenedBy(int extra) => FeastTask(
    id: id,
    dish: dish,
    label: label,
    kind: kind,
    start: start,
    minutes: minutes + extra < 0 ? 0 : minutes + extra,
    station: station,
    after: after,
    holdsMinutes: holdsMinutes,
    sources: sources,
    timer: timer,
  );

  FeastTask movedTo(int newStart) => FeastTask(
    id: id,
    dish: dish,
    label: label,
    kind: kind,
    start: newStart,
    minutes: minutes,
    station: station,
    after: after,
    holdsMinutes: holdsMinutes,
    sources: sources,
    timer: timer,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'dish': dish,
    'label': label,
    'kind': kind.name,
    'start': formatClock(start),
    'minutes': minutes,
    if (station != null) 'station': station!.toJson(),
    if (after.isNotEmpty) 'after': after,
    if (holdsMinutes != null) 'holds_minutes': holdsMinutes,
    if (sources.isNotEmpty) 'sources': sources.toList()..sort(),
    if (timer != null) 'timer': timer!.toJson(),
  };
}

@immutable
class FeastPlan {
  const FeastPlan({required this.tasks});

  factory FeastPlan.fromJson(Object? json, [String path = 'plan']) {
    final map = readMap(json, path);
    return FeastPlan(
      tasks: [
        for (final (i, t) in readList(map, 'tasks', path).indexed)
          FeastTask.fromJson(t, '$path.tasks[$i]'),
      ],
    );
  }

  final List<FeastTask> tasks;

  FeastTask? taskById(String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  /// The plan after the cooks fell behind ([minutes] > 0) or got ahead
  /// ([minutes] < 0).
  ///
  /// Only tasks that have not started move. A task in [started] stays where
  /// it is: what is in the oven or on the hob is a fact, and a clash the
  /// shift causes is for [checkFeast] to show, not for the shift to hide.
  /// Nothing is replanned.
  FeastPlan nudged(int minutes, {required Set<String> started}) => FeastPlan(
    tasks: [
      for (final task in tasks)
        if (started.contains(task.id))
          task
        else
          task.movedTo(task.start + minutes),
    ],
  );

  /// Each task in [extra] made that many minutes longer.
  FeastPlan extended(Map<String, int> extra) => extra.isEmpty
      ? this
      : FeastPlan(
          tasks: [
            for (final task in tasks)
              if (extra[task.id] case final m? when m != 0)
                task.lengthenedBy(m)
              else
                task,
          ],
        );

  Map<String, Object?> toJson() => {
    'tasks': [for (final t in tasks) t.toJson()],
  };
}
