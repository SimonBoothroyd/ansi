// Writes the feast bundle's parity corpus: inputs for each function the
// `feast-plan` edge function calls (`lib/features/feast/server/
// feast_server.dart`), with the answer the Dart VM gives, one JSON object a
// line. `scripts/feast_bundle.sh` runs it, then runs the compiled bundle in
// Deno over the same lines and fails on any answer that differs.
//
//   dart run tool/feast_parity.dart <feast_example.json> \
//     <feast_recipe_turn.json> <feast_christmas.json>
//
// The corpus is synthetic: the three committed fixtures, and mutants of them
// that break each of the checker's rules, a breakdown's checks, the key's
// inputs and the setup's, and code's first draft over Christmas's
// breakdowns. The owner's household never goes in it.
import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/server/feast_server.dart';

void main(List<String> args) {
  if (args.length != 3) {
    stderr.writeln(
      'usage: dart run tool/feast_parity.dart '
      '<feast_example.json> <feast_recipe_turn.json> <feast_christmas.json>',
    );
    exitCode = 2;
    return;
  }
  final example = _object(File(args[0]).readAsStringSync());
  final recipeTurn = _object(File(args[1]).readAsStringSync());
  final christmas = _object(File(args[2]).readAsStringSync());
  final out = StringBuffer();
  void emit(String fn, Object? input) {
    final text = jsonEncode(input);
    final expected = switch (fn) {
      'check' => feastServerCheck(text),
      'problems' => feastServerBreakdownProblems(text),
      'key' => feastServerBreakdownKey(text),
      'draft' => feastServerDraft(text),
      _ => feastServerBegin(text),
    };
    out.writeln(jsonEncode({'fn': fn, 'input': text, 'expected': expected}));
  }

  final setup = _object(jsonEncode(example['setup']));
  final plan = _object(jsonEncode(example['plan']));
  for (final mutant in _planMutants(setup, plan)) {
    emit('check', mutant);
  }

  for (final mutant in _christmasMutants(christmas)) {
    emit('check', mutant);
  }

  for (final input in _draftInputs(christmas, example)) {
    emit('draft', input);
  }

  final breakdown = _object(jsonEncode(example['breakdown']));
  final payload = _gravyPayload(setup, breakdown);
  for (final mutant in _breakdownMutants(payload, breakdown)) {
    emit('problems', mutant);
  }

  final recipe = _object(jsonEncode(recipeTurn['turn']));
  final servings = recipeTurn['servings']! as num;
  final keyed = {
    'dish': recipe['dish'],
    'recipe_id': 'r-roast',
    'servings': servings,
    'recipe': recipe,
    'timers': <String, Object?>{},
  };
  emit('key', keyed);
  emit('key', {...keyed, 'servings': servings * 2});
  emit('key', {...keyed, 'recipe_id': 'another'});
  emit('key', {
    ...keyed,
    'recipe': {...recipe, 'title': 'Crispier Roast Potatoes'},
  });
  emit('key', {...keyed, 'dish': ''});
  emit('key', 'not a payload');

  final inputs = {
    'title': 'Sunday lunch',
    'day': '2026-12-20',
    'servings': 4,
    'eat_at': '13:00',
    'cooks': 1,
    'kitchen': {
      'ovens': [
        {'shelves': 2, 'sheets': 1},
      ],
      'rings': {'small': 0, 'medium': 2, 'large': 0},
    },
    'dishes': 1,
  };
  final begin = {
    'inputs': inputs,
    'payloads': [payload],
    'breakdowns': [breakdown],
  };
  emit('begin', begin);
  emit('begin', {
    ...begin,
    'inputs': {
      ...inputs,
      'cooks': 2,
      'eat_at': '18:30',
      'kitchen': {
        'ovens': [
          {'shelves': 2, 'sheets': 2},
          {'shelves': 1, 'sheets': 1},
        ],
        'rings': {'small': 1, 'medium': 2, 'large': 1},
      },
    },
  });
  emit('begin', {...begin, 'breakdowns': <Object?>[]});
  emit('begin', {
    ...begin,
    'inputs': {...inputs, 'eat_at': '25:00'},
  });
  emit('begin', {
    ...begin,
    'inputs': {...inputs, 'kitchen': null},
  });
  stdout.write(out);
}

/// Code's first draft over Christmas's breakdowns: as the owner ran it,
/// with two cooks, with one shelf and one ring (the clashes it keeps move),
/// and over the example's one breakdown; then input it cannot read.
List<Object?> _draftInputs(
  Map<String, Object?> christmas,
  Map<String, Object?> example,
) {
  final setup = Map<String, Object?>.from(christmas['setup']! as Map);
  final breakdowns = christmas['breakdowns'];
  return [
    {'setup': setup, 'breakdowns': breakdowns},
    {
      'setup': {...setup, 'cooks': 2},
      'breakdowns': breakdowns,
    },
    {
      'setup': {
        ...setup,
        'kitchen': {
          'ovens': [
            {'id': 'oven', 'name': 'the oven', 'shelves': 1},
          ],
          'hob_rings': 1,
        },
      },
      'breakdowns': breakdowns,
    },
    {
      'setup': example['setup'],
      'breakdowns': [example['breakdown']],
    },
    {'setup': setup, 'breakdowns': 'none'},
    {
      'setup': setup,
      'breakdowns': [
        {'dish': 'x'},
      ],
    },
  ];
}

Map<String, Object?> _object(String text) =>
    Map<String, Object?>.from(jsonDecode(text) as Map);

List<Map<String, Object?>> _tasks(Map<String, Object?> plan) => [
  for (final t in plan['tasks']! as List) Map<String, Object?>.from(t as Map),
];

/// Christmas's four plans (the draft at every recipe's figure, two whole
/// oven plans and one baked early), then the whole plans changed so their
/// clashes and the table rule move: two cooks (no hands clash), the
/// Yorkshires cut short, the stuffing taken out at the change of
/// temperature, and the nut roast left standing with nobody on it.
List<Object?> _christmasMutants(Map<String, Object?> christmas) {
  final setup = Map<String, Object?>.from(christmas['setup']! as Map);
  final plans = Map<String, Object?>.from(christmas['plans']! as Map);
  Map<String, Object?> planOf(String name) => _object(jsonEncode(plans[name]));
  Map<String, Object?> changed(
    String name,
    void Function(List<Map<String, Object?>> tasks) change, {
    Map<String, Object?>? setupOverride,
  }) {
    final tasks = _tasks(planOf(name));
    change(tasks);
    return {
      'setup': setupOverride ?? setup,
      'plan': {'tasks': tasks},
    };
  }

  Map<String, Object?> task(List<Map<String, Object?>> tasks, String id) =>
      tasks.firstWhere((t) => t['id'] == id);
  return [
    for (final name in plans.keys) {'setup': setup, 'plan': planOf(name)},
    {
      'setup': {...setup, 'cooks': 2},
      'plan': planOf('at_recipe'),
    },
    changed('all_200', (t) => task(t, 'yo-bake')['minutes'] = 15),
    changed('then_220', (t) => t.removeWhere((x) => x['id'] == 'st-finish')),
    changed('all_200', (t) {
      task(t, 'nr-stand')
        ..remove('timer')
        ..['sources'] = ['step:nut-roast.3', 'timer:nut-roast.3.2']
        ..['start'] = '13:55'
        ..['minutes'] = 5;
    }),
    // A setup from before the recipe's oven figures: no dish is moved, so
    // the stuffing's 20 minutes are short of its timer.
    changed(
      'moved_short',
      (_) {},
      setupOverride: {
        ...setup,
        'holds': {
          for (final MapEntry(:key, :value)
              in (setup['holds']! as Map<String, Object?>).entries)
            key: {...value! as Map<String, Object?>}..remove('temp_c'),
        },
      },
    ),
    // A cold dish, made in the morning and never on the heat.
    changed(
      'all_200',
      (t) => t.add({
        'id': 'tr-make',
        'dish': 'trifle',
        'label': 'Layer the trifle, into the fridge',
        'kind': 'hands',
        'start': '09:30',
        'minutes': 30,
        'sources': ['step:trifle.1'],
      }),
      setupOverride: {
        ...setup,
        'dishes': [
          ...setup['dishes']! as List,
          {'id': 'trifle', 'title': 'Trifle'},
        ],
        'required_sources': [
          ...setup['required_sources']! as List,
          'step:trifle.1',
        ],
      },
    ),
  ];
}

/// The fixture's plan and setup, then each broken one way.
List<Object?> _planMutants(
  Map<String, Object?> setup,
  Map<String, Object?> plan,
) {
  Map<String, Object?> withTasks(List<Map<String, Object?>> tasks) => {
    'setup': setup,
    'plan': {'tasks': tasks},
  };
  Map<String, Object?> each(
    void Function(Map<String, Object?> task, int i) change,
  ) {
    final tasks = _tasks(plan);
    for (final (i, t) in tasks.indexed) {
      change(t, i);
    }
    return withTasks(tasks);
  }

  Map<String, Object?> one(void Function(Map<String, Object?> task) change) {
    final tasks = _tasks(plan);
    change(tasks.last);
    return withTasks(tasks);
  }

  Map<String, Object?> setupWith(Map<String, Object?> changes) => {
    'setup': {...setup, ...changes},
    'plan': plan,
  };

  final tasks = _tasks(plan);
  return [
    {'setup': setup, 'plan': plan},
    each((t, _) => t['start'] = _later(t['start']! as String, 15)),
    each((t, _) => t['start'] = _later(t['start']! as String, -400)),
    each((t, _) => t['minutes'] = (t['minutes']! as num) * 3),
    each((t, _) => t['minutes'] = 0),
    each((t, _) => t['kind'] = 'hands'),
    each((t, _) => t['sources'] = <Object?>[]),
    each((t, _) => t['holds_minutes'] = 0),
    each((t, i) {
      if (t['station'] case {'oven': _}) {
        t['station'] = {'oven': 'oven', 'shelf': 1, 'temp_c': 150 + i * 10};
      }
    }),
    each((t, _) {
      if (t['station'] case {'hob': _}) t['station'] = {'hob': 1};
    }),
    withTasks(tasks.sublist(1)),
    withTasks([...tasks, tasks.first]),
    one((t) => t['after'] = ['nobody']),
    one((t) => t['after'] = [t['id']]),
    one((t) => t['dish'] = 'pudding'),
    one((t) => t['station'] = {'oven': 'oven-9', 'shelf': 1, 'temp_c': 200}),
    one((t) => t['start'] = '7 o’clock'),
    one((t) => t['minutes'] = -5),
    one((t) => t['kind'] = 'resting'),
    one((t) => t['label'] = ''),
    setupWith({'cooks': 1}),
    setupWith({'serve_at': '11:00'}),
    setupWith({
      'kitchen': {'ovens': <Object?>[], 'hob_rings': 1},
    }),
    setupWith({'kitchen': 'a kitchen'}),
    {'setup': setup},
    {'setup': setup, 'plan': 'a plan'},
    'not even an object',
  ];
}

/// The work the fixture's gravy breakdown must cover, as a payload.
Map<String, Object?> _gravyPayload(
  Map<String, Object?> setup,
  Map<String, Object?> breakdown,
) {
  final sources = <String>{
    for (final t in breakdown['tasks']! as List)
      for (final s in (t as Map)['sources']! as List) '$s',
  };
  return {
    'dish': breakdown['dish'],
    'recipe_id': 'r-gravy',
    'servings': 4,
    'recipe': {
      'dish': breakdown['dish'],
      'title': 'Gravy',
      'required_sources': [
        for (final s in setup['required_sources']! as List)
          if (sources.contains(s)) s,
      ],
    },
    'timers': {
      for (final MapEntry(:key, :value) in (setup['timers']! as Map).entries)
        if ('$key'.startsWith('${breakdown['dish']}.')) key: value,
    },
  };
}

List<Object?> _breakdownMutants(
  Map<String, Object?> payload,
  Map<String, Object?> breakdown,
) {
  final tasks = [
    for (final t in breakdown['tasks']! as List)
      Map<String, Object?>.from(t as Map),
  ];
  Map<String, Object?> with_(Map<String, Object?> b) => {
    'payload': payload,
    'breakdown': b,
  };
  final recipe = Map<String, Object?>.from(payload['recipe']! as Map);
  return [
    with_(breakdown),
    with_({...breakdown, 'dish': 'roast-veg'}),
    with_({...breakdown, 'tasks': <Object?>[]}),
    with_({...breakdown, 'tasks': tasks.sublist(1)}),
    with_({
      ...breakdown,
      'tasks': [...tasks, tasks.first],
    }),
    with_({
      ...breakdown,
      'tasks': [
        for (final t in tasks)
          {
            ...t,
            'after': ['gravy-99'],
          },
      ],
    }),
    with_({
      ...breakdown,
      'tasks': [
        for (final t in tasks) {...t, 'minutes_low': 20, 'minutes_high': 5},
      ],
    }),
    with_({
      ...breakdown,
      'tasks': [
        for (final t in tasks) {...t, 'kind': 'sometimes'},
      ],
    }),
    with_({'dish': 'gravy'}),
    {
      'payload': {
        ...payload,
        'recipe': {
          ...recipe,
          'required_sources': [
            ...recipe['required_sources']! as List,
            'step:gravy.9',
          ],
        },
      },
      'breakdown': breakdown,
    },
    {'payload': 'nothing', 'breakdown': breakdown},
  ];
}

/// [clock] moved by [minutes], kept on the day.
String _later(String clock, int minutes) {
  final parts = clock.split(':');
  final at = int.parse(parts[0]) * 60 + int.parse(parts[1]) + minutes;
  final kept = at.clamp(0, 24 * 60 - 1);
  return '${(kept ~/ 60).toString().padLeft(2, '0')}:'
      '${(kept % 60).toString().padLeft(2, '0')}';
}
