/// What a feast is planned against: the kitchen, the cooks, the dishes, the
/// serving time and the work the recipes ask for. Pure Dart.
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

/// A pair of hands: a household member, or a guest who is only a name.
@immutable
class FeastCook {
  const FeastCook({required this.id, required this.name});

  factory FeastCook.fromJson(Object? json, String path) {
    final map = readMap(json, path);
    return FeastCook(
      id: readString(map, 'id', path),
      name: readString(map, 'name', path),
    );
  }

  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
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
  });

  factory FeastSetup.fromJson(Object? json, [String path = 'setup']) {
    final map = readMap(json, path);
    return FeastSetup(
      serveAt: readClock(map, 'serve_at', path),
      kitchen: FeastKitchen.fromJson(map['kitchen'], '$path.kitchen'),
      cooks: [
        for (final (i, c) in readList(map, 'cooks', path).indexed)
          FeastCook.fromJson(c, '$path.cooks[$i]'),
      ],
      dishes: [
        for (final (i, d) in readList(map, 'dishes', path).indexed)
          FeastDish.fromJson(d, '$path.dishes[$i]'),
      ],
      requiredSources: map.containsKey('required_sources')
          ? readStringList(map, 'required_sources', path).toSet()
          : const {},
    );
  }

  /// When everything is on the table, in minutes since midnight.
  final int serveAt;
  final FeastKitchen kitchen;
  final List<FeastCook> cooks;
  final List<FeastDish> dishes;

  /// The work the recipes ask for, as source refs (`step:<key>`,
  /// `timer:<key>`, `line:<id>`). Every one must be covered by some task's
  /// sources; which lines and steps count as work is decided where the
  /// setup is built, not here.
  final Set<String> requiredSources;

  FeastCook? cookById(String id) {
    for (final cook in cooks) {
      if (cook.id == id) return cook;
    }
    return null;
  }

  FeastDish? dishById(String id) {
    for (final dish in dishes) {
      if (dish.id == id) return dish;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'serve_at': formatClock(serveAt),
    'kitchen': kitchen.toJson(),
    'cooks': [for (final c in cooks) c.toJson()],
    'dishes': [for (final d in dishes) d.toJson()],
    if (requiredSources.isNotEmpty)
      'required_sources': requiredSources.toList()..sort(),
  };
}
