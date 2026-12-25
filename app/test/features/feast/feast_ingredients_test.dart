/// What each job needs and what the feast needs, read from the recipes: a
/// step's lines on the jobs that do it, part of a line said as part, a line
/// of another dish, a recipe whose steps changed, servings, and one row an
/// ingredient with every dish that wants it.
library;

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/feast/domain/feast_ingredients.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:ansi/features/recipes/domain/method_step.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

LineItem _line(
  String id,
  String name,
  double? quantity,
  Unit unit, {
  String? note,
  bool optional = false,
}) => LineItem(
  id: id,
  ingredientId: 'i-${name.toLowerCase()}',
  ingredientName: name,
  quantity: quantity,
  unit: unit,
  note: note,
  optional: optional,
);

MethodRef _ref(String id, [ChipAmountRule rule = ChipAmountRule.showAmount]) =>
    MethodRef(refs: [id], label: id, amountRule: rule);

final _roast = Recipe(
  id: 'r-nut',
  title: 'Nut Roast',
  servingsBase: 4,
  groups: [
    IngredientGroup(
      id: 'g',
      items: [
        _line('mush', 'White mushrooms', 8, oz, note: 'chopped'),
        _line('cash', 'Cashews', 8, oz),
        _line('onion', 'Onion', 1, pieces, note: 'finely chopped'),
        _line('butter', 'Butter', 2, oz),
        _line('thyme', 'Thyme', 1, tsp, optional: true),
      ],
    ),
  ],
  methodSteps: [
    MethodStep(tokens: [_ref('mush'), _ref('cash'), _ref('thyme')]),
    MethodStep(
      tokens: [
        _ref('butter', ChipAmountRule.partial),
        _ref('mush', ChipAmountRule.hideAmount),
        const MethodTimer(lowSeconds: 600, highSeconds: 600),
      ],
    ),
  ],
);

final _stuffing = Recipe(
  id: 'r-st',
  title: 'Stuffing',
  servingsBase: 4,
  groups: [
    IngredientGroup(id: 'g2', items: [_line('st-onion', 'Onion', 2, pieces)]),
  ],
  steps: const ['Fry the onion.'],
);

FeastSetup _setup({
  List<String> sources = const [
    'line:onion',
    'step:nut-roast.1',
    'step:nut-roast.2',
    'timer:nut-roast.2.1',
    'step:stuffing.1',
  ],
}) => FeastSetup.fromJson({
  'serve_at': '14:00',
  'kitchen': const {
    'ovens': [
      {'id': 'oven', 'name': 'the oven', 'shelves': 2},
    ],
    'hob_rings': 4,
  },
  'cooks': 1,
  'dishes': const [
    {'id': 'nut-roast', 'title': 'Nut Roast'},
    {'id': 'stuffing', 'title': 'Stuffing'},
  ],
  'required_sources': sources,
});

FeastTask _job(
  String id,
  String label,
  int start,
  Set<String> sources, {
  FeastTaskKind kind = FeastTaskKind.hands,
}) => FeastTask(
  id: id,
  dish: 'nut-roast',
  label: label,
  kind: kind,
  start: start,
  minutes: 5,
  sources: sources,
);

List<String> _said(
  List<FeastTask> tasks,
  String id, {
  FeastSetup? setup,
  double servings = 4,
}) => [
  for (final l in FeastIngredients.of(
    setup ?? _setup(),
    FeastPlan(tasks: tasks),
    (recipes: [_roast, _stuffing], servings: servings),
  ).forTask(id))
    '$l',
];

void main() {
  test('a job opens its own recipe at the first step it cites', () {
    int? step(List<String> sources) => feastStepOf(
      FeastTask.fromJson({
        'id': 't',
        'dish': 'nut-roast',
        'label': 'Bake',
        'kind': 'hands',
        'start': '12:00',
        'minutes': 5,
        'sources': sources,
      }, 't'),
    );
    expect(step(['line:abc', 'step:nut-roast.3']), 2);
    expect(step(['timer:nut-roast.4.1']), 3);
    expect(step(['step:roasties.1', 'step:nut-roast.2']), 1);
    expect(step(['line:abc']), isNull);
    expect(step([]), isNull);
  });

  test('one job for a step has all of its lines, amounts first', () {
    final t = _job('a', 'Get going', 600, {'step:nut-roast.1'});
    expect(_said([t], 'a'), [
      '8 oz White mushrooms',
      '8 oz Cashews',
      '1 tsp Thyme',
    ]);
  });

  test('jobs that share a step have the lines they name; a line nobody names '
      'is the first job’s', () {
    final jobs = [
      _job('b', 'Grind the cashews', 610, {'step:nut-roast.1'}),
      _job('a', 'Chop the mushrooms', 600, {'step:nut-roast.1'}),
    ];
    expect(_said(jobs, 'a'), ['8 oz White mushrooms', '1 tsp Thyme']);
    expect(_said(jobs, 'b'), ['8 oz Cashews']);
  });

  test('part of a line says so, and one only mentioned again is not shown; '
      'what cooks alone says nothing while hands do the step', () {
    final jobs = [
      _job('a', 'Melt it and fry', 600, {'step:nut-roast.2'}),
      _job('b', 'It fries', 605, {
        'timer:nut-roast.2.1',
      }, kind: FeastTaskKind.passive),
    ];
    expect(_said(jobs, 'a'), ['part of 2 oz Butter']);
    expect(_said(jobs, 'b'), isEmpty);
    expect(_said([jobs.last], 'b'), ['part of 2 oz Butter']);
  });

  test('a line cited by name is shown whichever dish the job is for', () {
    final t = _job('a', 'Chop the onions', 600, {
      'line:onion',
      'line:st-onion',
    });
    expect(_said([t], 'a'), ['1 Onion', '2 Onion']);
  });

  test('amounts are at the feast’s servings', () {
    final t = _job('a', 'Get going', 600, {'step:nut-roast.1'});
    expect(_said([t], 'a', servings: 8).first, '16 oz White mushrooms');
  });

  test('a recipe with other steps than the plan’s says nothing by step, and '
      'its cited lines still stand', () {
    final t = _job('a', 'Get going', 600, {'step:nut-roast.1', 'line:onion'});
    final setup = _setup(sources: ['step:nut-roast.1', 'step:stuffing.1']);
    expect(_said([t], 'a', setup: setup), ['1 Onion']);
  });

  test('everything: one row an ingredient, by name, each dish with its own '
      'amount and note', () {
    final all = FeastIngredients.of(_setup(), const FeastPlan(tasks: []), (
      recipes: [_roast, _stuffing],
      servings: 4,
    )).all;
    expect(all.map((i) => i.name), [
      'Butter',
      'Cashews',
      'Onion',
      'Thyme',
      'White mushrooms',
    ]);
    final onion = all[2];
    expect(
      [for (final u in onion.uses) (u.dish, u.amount, u.note)],
      [('nut-roast', '1', 'finely chopped'), ('stuffing', '2', null)],
    );
    expect(all[3].uses.single.optional, isTrue);
  });
}
