import 'dart:convert';

import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';

/// A small Sunday dinner: one oven with three shelves, four rings, two
/// cooks, serving at 14:00. As [taskJson] times it, its hot dishes come off
/// the heat before the table, which the timeline and the live plan read
/// as they are; [tableTaskJson] times them to the table, and passes every
/// rule. None of its tasks is
/// dry prep: the batter is a component, made when the Yorkshires want it.
/// Every task cites the recipe work it comes from.
Map<String, Object?> setupJson() => {
  'serve_at': '14:00',
  'kitchen': {
    'ovens': [
      {'id': 'main', 'name': 'the oven', 'shelves': 3},
    ],
    'hob_rings': 4,
  },
  'cooks': 2,
  'dishes': [
    {'id': 'roast', 'title': 'Vegan roast'},
    {'id': 'yorks', 'title': 'Yorkshires'},
    {'id': 'gravy', 'title': 'Gravy'},
  ],
  'required_sources': ['step:r1', 'timer:y1', 'line:g1'],
  'timers': {
    'y1': {'low_seconds': 1200, 'high_seconds': 1500},
  },
};

/// The plan's tasks as the model writes them, keyed by id so a test can
/// change one and parse the rest unchanged.
Map<String, Map<String, Object?>> taskJson() => {
  'r1': {
    'id': 'r1',
    'dish': 'roast',
    'label': 'Roast in',
    'kind': 'hands',
    'start': '12:00',
    'minutes': 5,
    'sources': ['step:r1'],
  },
  'r2': {
    'id': 'r2',
    'dish': 'roast',
    'label': 'Roast cooks',
    'kind': 'passive',
    'start': '12:05',
    'minutes': 60,
    'station': {'oven': 'main', 'shelf': 1, 'temp_c': 200},
    'after': ['r1'],
    'holds_minutes': 30,
    'sources': ['step:r1'],
  },
  'r3': {
    'id': 'r3',
    'dish': 'roast',
    'label': 'Rest and carve',
    'kind': 'hands',
    'start': '13:30',
    'minutes': 15,
    'after': ['r2'],
    'holds_minutes': 20,
    'sources': ['step:r1'],
  },
  'y1': {
    'id': 'y1',
    'dish': 'yorks',
    'label': 'Whisk the batter',
    'kind': 'hands',
    'start': '11:45',
    'minutes': 10,
    'sources': ['step:y1'],
  },
  'y2': {
    'id': 'y2',
    'dish': 'yorks',
    'label': 'Yorkshires bake',
    'kind': 'passive',
    'start': '13:10',
    'minutes': 20,
    'station': {'oven': 'main', 'shelf': 1, 'temp_c': 220},
    'after': ['y1'],
    'holds_minutes': 30,
    'sources': ['timer:y1'],
    'timer': {'low_seconds': 1200, 'high_seconds': 1500},
  },
  'g1': {
    'id': 'g1',
    'dish': 'gravy',
    'label': 'Gravy simmers',
    'kind': 'passive',
    'start': '13:00',
    'minutes': 40,
    'station': {'hob': 1},
    'sources': ['line:g1'],
  },
};

/// [taskJson] with every hot dish off the heat at the table: the roast
/// cooks until 13:40 and is carved until 14:00, the Yorkshires bake until
/// 14:00, the gravy simmers until 14:00. The heat still goes on at 12:05.
Map<String, Map<String, Object?>> tableTaskJson() {
  final tasks = taskJson();
  tasks['r2']!['minutes'] = 95;
  tasks['r3']!
    ..['start'] = '13:40'
    ..['minutes'] = 20;
  tasks['y2']!['start'] = '13:40';
  tasks['g1']!['minutes'] = 60;
  return tasks;
}

FeastSetup setup([void Function(Map<String, Object?> json)? edit]) {
  final json = setupJson();
  edit?.call(json);
  return FeastSetup.fromJson(json);
}

/// The plan, after [edit] has changed the tasks' JSON.
FeastPlan plan([void Function(Map<String, Map<String, Object?>> tasks)? edit]) {
  final tasks = taskJson();
  edit?.call(tasks);
  return FeastPlan.fromJson({'tasks': tasks.values.toList()});
}

/// [tableTaskJson]'s plan, after [edit] has changed the tasks' JSON.
FeastPlan tablePlan([
  void Function(Map<String, Map<String, Object?>> tasks)? edit,
]) {
  final tasks = tableTaskJson();
  edit?.call(tasks);
  return FeastPlan.fromJson({'tasks': tasks.values.toList()});
}

/// The checker's input: the setup and [tableTaskJson]'s plan, unless
/// overridden.
String tableInput({Object? setupOverride, Object? planOverride}) => jsonEncode({
  'setup': setupOverride ?? setupJson(),
  'plan': planOverride ?? {'tasks': tableTaskJson().values.toList()},
});

String input({Object? setupOverride, Object? planOverride}) => jsonEncode({
  'setup': setupOverride ?? setupJson(),
  'plan': planOverride ?? {'tasks': taskJson().values.toList()},
});

/// Slides everything but what has started, for a plan in the wrong place.
extension NudgedPlan on FeastPlan {
  FeastPlan nudged(int minutes, {required Set<String> started}) => FeastPlan(
    tasks: [
      for (final t in tasks)
        if (started.contains(t.id)) t else t.movedTo(t.start + minutes),
    ],
  );
}
