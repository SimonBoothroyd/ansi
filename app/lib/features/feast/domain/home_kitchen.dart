/// What a home's kitchen has, for planning a feast there. Pure Dart.
///
/// The kitchen is the home's, set once in Account (or the first time a
/// feast is planned there) and sent to the planner whole, so it never asks.
/// Stored on the home's row as `{"ovens": [{"shelves", "sheets"}], "rings":
/// {"small", "medium", "large"}}`.
library;

import 'package:meta/meta.dart';

import 'feast_setup.dart';

/// The most of each count the kitchen's `−`/`+` go to. Fewest: one oven, one
/// shelf, one baking sheet, no rings.
const kMaxOvens = 4;
const kMaxShelves = 8;
const kMaxSheets = 6;
const kMaxRings = 8;

/// One oven: how many shelves, and how many baking sheets fit on each.
@immutable
class HomeOven {
  const HomeOven({this.shelves = 2, this.sheets = 1});

  final int shelves;
  final int sheets;

  HomeOven copyWith({int? shelves, int? sheets}) =>
      HomeOven(shelves: shelves ?? this.shelves, sheets: sheets ?? this.sheets);

  @override
  bool operator ==(Object other) =>
      other is HomeOven && other.shelves == shelves && other.sheets == sheets;

  @override
  int get hashCode => Object.hash(shelves, sheets);
}

@immutable
class HomeKitchen {
  const HomeKitchen({
    this.ovens = const [HomeOven()],
    this.small = 0,
    this.medium = 0,
    this.large = 0,
  });

  /// The row's JSON, or null when it is not a kitchen this build can read:
  /// the section then reads as not set rather than inventing one.
  static HomeKitchen? tryParse(Object? json) {
    if (json is! Map) return null;
    final ovens = json['ovens'];
    final rings = json['rings'];
    if (ovens is! List || rings is! Map) return null;
    final read = <HomeOven>[];
    for (final o in ovens) {
      if (o is! Map) return null;
      final shelves = _count(o['shelves']);
      final sheets = _count(o['sheets']);
      if (shelves == null || shelves < 1 || sheets == null || sheets < 1) {
        return null;
      }
      read.add(HomeOven(shelves: shelves, sheets: sheets));
    }
    final small = _count(rings['small']) ?? 0;
    final medium = _count(rings['medium']) ?? 0;
    final large = _count(rings['large']) ?? 0;
    return HomeKitchen(ovens: read, small: small, medium: medium, large: large);
  }

  /// A kitchen the first-time sheet opens on: one oven, two shelves, a sheet
  /// on each, four medium rings.
  static const firstGuess = HomeKitchen(medium: 4);

  final List<HomeOven> ovens;
  final int small;
  final int medium;
  final int large;

  int get rings => small + medium + large;

  Map<String, Object?> toJson() => {
    'ovens': [
      for (final o in ovens) {'shelves': o.shelves, 'sheets': o.sheets},
    ],
    'rings': {'small': small, 'medium': medium, 'large': large},
  };

  /// How the planner sees it. An oven's `shelves` there are the places a
  /// tray can go (shelves × sheets on each), since the checker holds one
  /// thing to a place; the oven's name says it in the cook's words. Ring
  /// numbers run small first, then medium, then large.
  FeastKitchen toSetup() => FeastKitchen(
    ovens: [
      for (final (i, o) in ovens.indexed)
        FeastOven(
          id: ovens.length == 1 ? 'oven' : 'oven-${i + 1}',
          name: _ovenName(i, o),
          shelves: o.shelves * o.sheets,
        ),
    ],
    hobRings: rings,
  );

  String _ovenName(int i, HomeOven o) {
    final which = ovens.length == 1 ? 'the oven' : 'oven ${i + 1}';
    final shelves = '${o.shelves} ${o.shelves == 1 ? 'shelf' : 'shelves'}';
    if (o.sheets == 1) return '$which, $shelves';
    return '$which, $shelves, ${o.sheets} baking sheets on each: '
        '${o.shelves * o.sheets} places, ${o.sheets} to a shelf from the top';
  }

  /// The ring sizes, ring 1 first, beside [toSetup]'s `hob_rings`.
  List<String> get ringSizes => [
    for (var i = 0; i < small; i++) 'small',
    for (var i = 0; i < medium; i++) 'medium',
    for (var i = 0; i < large; i++) 'large',
  ];

  /// `1 oven, 2 shelves, 5 rings`: the wait screen's line.
  String describe() {
    final o = ovens.length;
    final shelves = ovens.fold<int>(0, (n, oven) => n + oven.shelves);
    return [
      '$o ${o == 1 ? 'oven' : 'ovens'}',
      '$shelves ${shelves == 1 ? 'shelf' : 'shelves'}',
      '$rings ${rings == 1 ? 'ring' : 'rings'}',
    ].join(', ');
  }

  HomeKitchen copyWith({
    List<HomeOven>? ovens,
    int? small,
    int? medium,
    int? large,
  }) => HomeKitchen(
    ovens: ovens ?? this.ovens,
    small: small ?? this.small,
    medium: medium ?? this.medium,
    large: large ?? this.large,
  );

  /// [ovens] made [count] long: a new oven copies the last one.
  HomeKitchen withOvens(int count) {
    if (count < 1) return this;
    final next = [
      for (var i = 0; i < count; i++)
        if (i < ovens.length)
          ovens[i]
        else if (ovens.isEmpty)
          const HomeOven()
        else
          ovens.last,
    ];
    return copyWith(ovens: next);
  }

  /// Without oven [index]; the last oven stays, since a kitchen has one.
  HomeKitchen withoutOven(int index) {
    if (ovens.length <= 1 || index < 0 || index >= ovens.length) return this;
    return copyWith(ovens: [...ovens]..removeAt(index));
  }

  @override
  bool operator ==(Object other) =>
      other is HomeKitchen &&
      other.small == small &&
      other.medium == medium &&
      other.large == large &&
      _sameOvens(other.ovens, ovens);

  @override
  int get hashCode => Object.hash(Object.hashAll(ovens), small, medium, large);
}

bool _sameOvens(List<HomeOven> a, List<HomeOven> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

int? _count(Object? value) => switch (value) {
  final int n when n >= 0 => n,
  final double d when d >= 0 && d == d.roundToDouble() => d.toInt(),
  _ => null,
};
