/// One recipe broken into the tasks a cook does on the day. Pure Dart.
///
/// The feast's first pass: the model reads one recipe (as
/// `feast_recipe_payload.dart` builds it) and answers in
/// `FEAST_BREAKDOWN_SCHEMA`'s shape. [FeastBreakdown.fromJson] reads it at the
/// boundary, naming the field it could not read, and [feastBreakdownProblems]
/// holds it to the recipe it was asked about. Only a breakdown with no
/// problems is cached or planned from.
library;

import 'package:meta/meta.dart';

import 'feast_json.dart';
import 'feast_plan.dart' show FeastTaskKind;
import 'feast_setup.dart' show FeastHold, FeastTimer;

/// Where a breakdown task happens.
enum FeastPlace { oven, hob, none }

@immutable
class FeastBreakdownTask {
  const FeastBreakdownTask({
    required this.id,
    required this.label,
    required this.kind,
    required this.minutesLow,
    required this.minutesHigh,
    required this.place,
    required this.sources,
    this.tempC,
    this.after = const [],
    this.holdsMinutes,
    this.prep = false,
    this.timer,
  });

  factory FeastBreakdownTask.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    final kindText = readString(map, 'kind', path);
    final placeText = readString(map, 'place', path);
    return FeastBreakdownTask(
      id: readString(map, 'id', path),
      label: readString(map, 'label', path),
      kind: switch (kindText) {
        'hands' => FeastTaskKind.hands,
        'passive' => FeastTaskKind.passive,
        _ => throw FormatException(
          '$path.kind: expected "hands" or "passive", got "$kindText"',
        ),
      },
      minutesLow: readNonNegativeInt(map, 'minutes_low', path),
      minutesHigh: readNonNegativeInt(map, 'minutes_high', path),
      place: switch (placeText) {
        'oven' => FeastPlace.oven,
        'hob' => FeastPlace.hob,
        'none' => FeastPlace.none,
        _ => throw FormatException(
          '$path.place: expected "oven", "hob" or "none", got "$placeText"',
        ),
      },
      tempC: readOptionalInt(map, 'temp_c', path),
      after: map['after'] == null
          ? const []
          : readStringList(map, 'after', path),
      sources: readStringList(map, 'sources', path),
      holdsMinutes: map['holds_minutes'] == null
          ? null
          : readNonNegativeInt(map, 'holds_minutes', path),
      prep: readOptionalBool(map, 'prep', path),
      timer: map['timer'] == null
          ? null
          : FeastTimer.fromJson(map['timer'], '$path.timer'),
    );
  }

  /// `<dish>-<n>`, in the order the work is done.
  final String id;

  /// What the cook reads, with the amounts at the servings it is cooked at.
  final String label;
  final FeastTaskKind kind;
  final int minutesLow;
  final int minutesHigh;
  final FeastPlace place;

  /// The oven figure as the recipe gives it; null off the oven.
  final int? tempC;

  /// Ids of the tasks that finish before it starts.
  final List<String> after;

  /// The recipe work it covers: `step:…`, `timer:…`, `line:…`.
  final List<String> sources;

  /// How long its result can wait; null waits as long as it likes.
  final int? holdsMinutes;

  /// Dry prep: it only gets ingredients or equipment ready.
  final bool prep;

  /// The recipe timer behind it.
  final FeastTimer? timer;
}

/// One recipe's tasks.
@immutable
class FeastBreakdown {
  const FeastBreakdown({required this.dish, required this.tasks});

  factory FeastBreakdown.fromJson(Object? json, [String path = 'breakdown']) {
    final map = readMap(json, path);
    return FeastBreakdown(
      dish: readString(map, 'dish', path),
      tasks: [
        for (final (i, t) in readList(map, 'tasks', path).indexed)
          FeastBreakdownTask.fromJson(t, '$path.tasks[$i]'),
      ],
    );
  }

  final String dish;
  final List<FeastBreakdownTask> tasks;

  /// Each task's hold, prep mark and oven figure by its id, with the refs it
  /// cites: what a feast's setup carries so the checker holds a plan to the
  /// recipe's own holds rather than the plan's, and knows a moved dish.
  Map<String, FeastHold> get holds => {
    for (final t in tasks)
      t.id: FeastHold(
        minutes: t.holdsMinutes,
        sources: t.sources.toSet(),
        prep: t.prep,
        tempC: t.place == FeastPlace.oven ? t.tempC : null,
      ),
  };
}

/// Every way [breakdown] fails the recipe it was asked about, one sentence
/// each. Empty means it can be cached and planned from.
///
/// It must be for [dish], have tasks with ids of their own, each citing the
/// work it comes from and waiting only on tasks of the breakdown, with a
/// range that runs low to high, and between them cover every one of
/// [requiredSources].
List<String> feastBreakdownProblems(
  FeastBreakdown breakdown, {
  required String dish,
  required Iterable<String> requiredSources,
}) {
  final problems = <String>[];
  if (breakdown.dish != dish) {
    problems.add('It is for the dish "${breakdown.dish}", not "$dish".');
  }
  if (breakdown.tasks.isEmpty) problems.add('It has no tasks.');
  final ids = <String>{};
  for (final t in breakdown.tasks) {
    if (!ids.add(t.id)) problems.add('Two tasks are called "${t.id}".');
  }
  final covered = <String>{};
  for (final t in breakdown.tasks) {
    covered.addAll(t.sources);
    if (t.sources.isEmpty) {
      problems.add('"${t.label}" cites no recipe work.');
    }
    if (t.minutesHigh < t.minutesLow) {
      problems.add(
        '"${t.label}" takes ${t.minutesLow} to ${t.minutesHigh} '
        'minutes.',
      );
    }
    for (final waited in t.after) {
      if (!ids.contains(waited)) {
        problems.add('"${t.label}" waits on "$waited", which is no task.');
      }
    }
  }
  for (final source in requiredSources) {
    if (!covered.contains(source)) {
      problems.add('No task covers $source.');
    }
  }
  return problems;
}
