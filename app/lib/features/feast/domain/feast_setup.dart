/// What a feast is planned against: the kitchen, how many are cooking, the
/// dishes, the serving time and the work the recipes ask for. Pure Dart.
///
/// The setup comes from the app and the cook, never from the model: a plan
/// is checked against the kitchen the cook described, so a model that
/// invents a second oven fails the check instead of getting one.
library;

import 'package:meta/meta.dart';

import 'feast_clock.dart';
import 'feast_json.dart';

@immutable
class FeastOven {
  const FeastOven({required this.id, required this.name, required this.shelves})
    : assert(shelves > 0, 'an oven has at least one shelf');

  factory FeastOven.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    return FeastOven(
      id: readString(map, 'id', path),
      name: readString(map, 'name', path),
      shelves: readPositiveInt(map, 'shelves', path),
    );
  }

  final String id;
  final String name;
  final int shelves;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'shelves': shelves};
}

/// The ovens and hob rings a home has.
@immutable
class FeastKitchen {
  const FeastKitchen({required this.ovens, required this.hobRings})
    : assert(hobRings >= 0, 'a kitchen has no fewer than no rings');

  factory FeastKitchen.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    return FeastKitchen(
      ovens: [
        for (final (i, o) in readList(map, 'ovens', path).indexed)
          FeastOven.fromJson(o, '$path.ovens[$i]'),
      ],
      hobRings: readNonNegativeInt(map, 'hob_rings', path),
    );
  }

  final List<FeastOven> ovens;
  final int hobRings;

  FeastOven? ovenById(String id) {
    for (final oven in ovens) {
      if (oven.id == id) return oven;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'ovens': [for (final o in ovens) o.toJson()],
    'hob_rings': hobRings,
  };
}

/// The fewest and most cooks a feast plans for: a count, never names. Its
/// one use is the cap on hands-on jobs at once.
const kFeastFewestCooks = 1;
const kFeastMostCooks = 4;

/// [n] held to [kFeastFewestCooks]..[kFeastMostCooks].
int feastCooksClamped(int n) => n < kFeastFewestCooks
    ? kFeastFewestCooks
    : n > kFeastMostCooks
    ? kFeastMostCooks
    : n;

/// A recipe's own timer, in its own words' range: the setup's, by key, and a
/// task's, behind it.
@immutable
class FeastTimer {
  const FeastTimer({required this.lowSeconds, required this.highSeconds})
    : assert(lowSeconds <= highSeconds, 'a range runs low to high');

  factory FeastTimer.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    final low = readPositiveInt(map, 'low_seconds', path);
    final high = readPositiveInt(map, 'high_seconds', path);
    if (high < low) {
      throw FormatException('$path: high_seconds is below low_seconds');
    }
    return FeastTimer(lowSeconds: low, highSeconds: high);
  }

  final int lowSeconds;
  final int highSeconds;

  Map<String, Object?> toJson() => {
    'low_seconds': lowSeconds,
    'high_seconds': highSeconds,
  };

  @override
  bool operator ==(Object other) =>
      other is FeastTimer &&
      other.lowSeconds == lowSeconds &&
      other.highSeconds == highSeconds;

  @override
  int get hashCode => Object.hash(lowSeconds, highSeconds);
}

/// What one breakdown task says of itself, as the breakdown gave it: how
/// long its result holds, whether it is prep, the recipe work it cites, and
/// the oven figure the recipe gives it. The breakdown read the recipe alone,
/// so these are the recipe's: a plan may shorten a hold, never lengthen it,
/// and cannot unmark prep.
@immutable
class FeastHold {
  const FeastHold({
    required this.minutes,
    this.sources = const {},
    this.prep = false,
    this.tempC,
  });

  factory FeastHold.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    return FeastHold(
      minutes: map['holds_minutes'] == null
          ? null
          : readNonNegativeInt(map, 'holds_minutes', path),
      sources: map['sources'] == null
          ? const {}
          : readStringList(map, 'sources', path).toSet(),
      prep: readOptionalBool(map, 'prep', path),
      tempC: readOptionalInt(map, 'temp_c', path),
    );
  }

  /// `null` waits as long as it likes.
  final int? minutes;

  /// `step:<key>`, `timer:<key>`, `line:<id>`.
  final Set<String> sources;

  /// Dry prep: hands-on work that only gets ingredients or equipment ready
  /// (measuring, chopping, peeling, greasing a tin), not making or combining
  /// a component. A breakdown saved before the field reads as `false`.
  final bool prep;

  /// The oven figure the recipe gives the task, in °C; `null` off the oven,
  /// or for a setup from before the field. A plan task set to another figure
  /// is a moved dish, whose time is the cook's: see `timerCutShort`.
  final int? tempC;

  Map<String, Object?> toJson() => {
    'holds_minutes': minutes,
    'sources': sources.toList()..sort(),
    if (prep) 'prep': true,
    if (tempC != null) 'temp_c': tempC,
  };
}

/// One recipe on the table.
@immutable
class FeastDish {
  const FeastDish({required this.id, required this.title});

  factory FeastDish.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    return FeastDish(
      id: readString(map, 'id', path),
      title: readString(map, 'title', path),
    );
  }

  final String id;
  final String title;

  Map<String, Object?> toJson() => {'id': id, 'title': title};
}

@immutable
class FeastSetup {
  const FeastSetup({
    required this.serveAt,
    required this.kitchen,
    required this.cooks,
    required this.dishes,
    this.requiredSources = const {},
    this.timers = const {},
    this.holds = const {},
  });

  factory FeastSetup.fromJson(Object? json, [String path = 'setup']) {
    final map = readMap(json, path);
    return FeastSetup(
      serveAt: readClock(map, 'serve_at', path),
      kitchen: FeastKitchen.fromJson(map['kitchen'], '$path.kitchen'),
      cooks: _readCooks(map, path),
      dishes: [
        for (final (i, d) in readList(map, 'dishes', path).indexed)
          FeastDish.fromJson(d, '$path.dishes[$i]'),
      ],
      requiredSources: map.containsKey('required_sources')
          ? readStringList(map, 'required_sources', path).toSet()
          : const {},
      timers: map['timers'] == null
          ? const {}
          : {
              for (final MapEntry(:key, :value) in readMap(
                map['timers'],
                '$path.timers',
              ).entries)
                key: FeastTimer.fromJson(value, '$path.timers["$key"]'),
            },
      holds: map['holds'] == null
          ? const {}
          : {
              for (final MapEntry(:key, :value) in readMap(
                map['holds'],
                '$path.holds',
              ).entries)
                key: FeastHold.fromJson(value, '$path.holds["$key"]'),
            },
    );
  }

  /// When everything is on the table, in minutes since midnight.
  final int serveAt;
  final FeastKitchen kitchen;

  /// How many are cooking, from [kFeastFewestCooks] to [kFeastMostCooks]:
  /// the most hands-on jobs the plan may run at once.
  final int cooks;
  final List<FeastDish> dishes;

  /// The work the recipes ask for, as source refs (`step:<key>`,
  /// `timer:<key>`, `line:<id>`). Every one must be covered by some task's
  /// sources; which lines and steps count as work is decided where the
  /// setup is built, not here.
  final Set<String> requiredSources;

  /// The recipes' timers in their own ranges, keyed as their refs name them
  /// (`timer:<key>`). The tasks covering one give it at least its low end. A
  /// setup without them has no lengths to hold a plan's timers to.
  final Map<String, FeastTimer> timers;

  /// Each breakdown task's hold and prep mark, by the task's id. A plan task
  /// covers the breakdown task whose id it keeps or, with an id of its own
  /// (a merge, a split, a rename), every breakdown task whose every ref it
  /// cites. It holds no longer than the loosest of them, and is prep when
  /// all of them are. A setup without them has only the plan's own holds to
  /// go by, and only its line-note tasks as prep.
  final Map<String, FeastHold> holds;

  /// This setup with the table laid at [at]: dinner moves with the plan.
  FeastSetup servingAt(int at) => FeastSetup(
    serveAt: at,
    kitchen: kitchen,
    cooks: cooks,
    dishes: dishes,
    requiredSources: requiredSources,
    timers: timers,
    holds: holds,
  );

  FeastDish? dishById(String id) {
    for (final dish in dishes) {
      if (dish.id == id) return dish;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'serve_at': formatClock(serveAt),
    'kitchen': kitchen.toJson(),
    'cooks': cooks,
    'dishes': [for (final d in dishes) d.toJson()],
    if (requiredSources.isNotEmpty)
      'required_sources': requiredSources.toList()..sort(),
    if (timers.isNotEmpty)
      'timers': {
        for (final key in timers.keys.toList()..sort())
          key: timers[key]!.toJson(),
      },
    if (holds.isNotEmpty)
      'holds': {
        for (final key in holds.keys.toList()..sort())
          key: holds[key]!.toJson(),
      },
  };
}

/// `cooks` as a count. A setup that lists its cooks (`[{id, name}]`) reads
/// as that many, held to the range.
int _readCooks(Map<String, Object?> map, String path) {
  if (map['cooks'] is List) {
    return feastCooksClamped(readList(map, 'cooks', path).length);
  }
  final n = readInt(map, 'cooks', path);
  if (n < kFeastFewestCooks || n > kFeastMostCooks) {
    throw FormatException(
      '$path.cooks: expected $kFeastFewestCooks to $kFeastMostCooks, got $n',
    );
  }
  return n;
}
