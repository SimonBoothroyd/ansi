/// *Make a batch*: from the Week's add door to the day's row, Cook's jar and
/// *All gone*.
library;

import 'dart:async';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/books/data/book_providers.dart';
import 'package:ansi/features/books/domain/book.dart';
import 'package:ansi/features/cook_plan/data/cook_plan_providers.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan_repository.dart';
import 'package:ansi/features/cook_plan/domain/jar_count.dart';
import 'package:ansi/features/cook_plan/domain/made_batch.dart';
import 'package:ansi/features/cook_plan/presentation/cook_view.dart';
import 'package:ansi/features/ingredients/data/ingredient_providers.dart';
import 'package:ansi/features/planning/data/planning_providers.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/domain/use_up.dart';
import 'package:ansi/features/planning/domain/use_up_repository.dart';
import 'package:ansi/features/planning/presentation/week_view.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import '../../helpers/fake_book_repository.dart';
import '../../helpers/fake_ingredient_repository.dart';
import '../../helpers/fake_leftover_repository.dart';
import '../../helpers/fake_made_batch_repository.dart';
import '../../helpers/fake_measure_repository.dart';
import '../../helpers/fake_planning_repository.dart';
import '../../helpers/fake_recipe_repository.dart';
import '../../helpers/fake_week_variant_repository.dart';
import '../../helpers/forui_semantics.dart';
import '../../helpers/pump_app.dart';

/// Monday 7 Sep 2026, in the morning.
final _now = DateTime(2026, 9, 7, 9);
final _sunday = DateTime(2026, 9, 13);

const _spice = RecipeSummary(
  id: 'spice',
  title: 'Garam Masala',
  servingsBase: null,
  keepsForDays: 180,
  yieldQty: 80,
  yieldUnit: g,
);

const _spiceRecipe = Recipe(
  id: 'spice',
  title: 'Garam Masala',
  servingsBase: null,
  keepsForDays: 180,
  groups: [
    IngredientGroup(
      id: 'g',
      items: [
        LineItem(
          id: 'l1',
          ingredientId: 'cumin',
          ingredientName: 'Cumin',
          quantity: 40,
          unit: g,
        ),
        LineItem(
          id: 'l2',
          ingredientId: 'cloves',
          ingredientName: 'Cloves',
          quantity: 5,
          unit: g,
        ),
      ],
    ),
  ],
);

class _NoSpare implements UseUpRepository {
  const _NoSpare();

  @override
  Future<UseUpFacts> lastWeekFor(
    DateTime weekStart, {
    required DateTime today,
  }) async => (spare: const <SpareFood>[], recipes: const <RecipeUse>[]);
}

/// Curry on Tuesday, cooked against whatever jars [made] has.
class _Kitchen implements CookPlanRepository {
  _Kitchen(this.made, {this.curry = true});

  final FakeMadeBatchRepository made;
  final bool curry;

  @override
  Stream<CookPlan> watchCookPlan(DateTime weekStart) =>
      made.watchMadeBatches().map(
        (jars) => buildCookPlan(
          [
            if (curry)
              const PlannedRecipe(
                recipeId: 'curry',
                title: 'Chicken Curry',
                servingsBase: 2,
                meals: [
                  CoveredMeal(
                    dayOfWeek: 1,
                    mealSlot: 'Dinner',
                    portions: 2,
                    entryId: 'e1',
                  ),
                ],
              ),
          ],
          components: {
            'curry': (
              title: 'Chicken Curry',
              servingsBase: 2,
              keepsForDays: null,
              freezable: false,
              freezerDays: null,
              measures: const [],
              yields: const [],
              components: [
                (
                  id: 'li',
                  subRecipeId: 'spice',
                  quantity: 8,
                  unit: g,
                  recipeMeasureId: null,
                  optional: false,
                ),
              ],
            ),
            'spice': (
              title: 'Garam Masala',
              servingsBase: null,
              keepsForDays: 180,
              freezable: false,
              freezerDays: null,
              measures: const [],
              yields: const [(qty: 80, unit: g)],
              components: const [],
            ),
          },
          jars: jars,
          weekStart: weekStart,
        ),
      );
}

MadeBatch _jar({DateTime? madeOn, double batches = 1, int? keeps = 180}) =>
    MadeBatch(
      id: 'jar',
      recipeId: 'spice',
      title: 'Garam Masala',
      batches: batches,
      madeOn: madeOn ?? _sunday,
      keepsForDays: keeps,
    );

Future<FakePlanningRepository> _pump(
  WidgetTester tester, {
  required FakeMadeBatchRepository made,
  String at = '/week',
  bool curry = true,
  double width = 402,
}) async {
  filterForuiSemanticsAssertions();
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final planner = FakePlanningRepository(const [
    Member(id: 'm1', displayName: 'Ada'),
  ]);
  await tester.pumpWidget(
    routedHost(
      initial: at,
      routes: {
        '/week': (_, state) => WeekView(
          weekKey: state.uri.queryParameters['week'],
          dayKey: state.uri.queryParameters['day'],
        ),
        '/cook': (_, _) => const CookView(),
        '/recipes/:id': (_, state) =>
            Text('recipe ${state.pathParameters['id']} ${state.uri.query}'),
      },
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        weekShapeProvider.overrideWithValue(WeekShape.monday),
        planningRepositoryProvider.overrideWithValue(planner),
        useUpRepositoryProvider.overrideWithValue(const _NoSpare()),
        cookPlanRepositoryProvider.overrideWithValue(
          _Kitchen(made, curry: curry),
        ),
        madeBatchRepositoryProvider.overrideWithValue(made),
        leftoverRepositoryProvider.overrideWithValue(FakeLeftoverRepository()),
        weekVariantRepositoryProvider.overrideWithValue(
          FakeWeekVariantRepository(),
        ),
        bookRepositoryProvider.overrideWithValue(
          const FakeBookRepository([Book(id: 'b1', name: 'Our Cookbook')]),
        ),
        ingredientRepositoryProvider.overrideWithValue(
          const ReadOnlyIngredientRepo(),
        ),
        measureRepositoryProvider.overrideWithValue(FakeMeasureRepo()),
        recipeRepositoryProvider.overrideWithValue(
          FakeRecipeRepository(
            summaries: const [
              _spice,
              RecipeSummary(
                id: 'curry',
                title: 'Chicken Curry',
                servingsBase: 2,
              ),
            ],
            recipe: _spiceRecipe,
          ),
        ),
      ],
    ),
  );
  await tester.pumpAndSettle();
  return planner;
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// Undoes from the toast, which stays up until it is tapped.
Future<void> _undo(WidgetTester tester) => _tap(tester, find.text('Undo'));

void main() {
  testWidgets('from a day’s add door: a recipe with no servings is offered as '
      'a batch, and made that day', (tester) async {
    final made = FakeMadeBatchRepository();
    final planner = await _pump(tester, made: made, curry: false);
    await _tap(tester, find.text('nothing planned').last);
    // It is there to pick without typing its name.
    await _tap(tester, find.text('Garam Masala'));

    expect(find.text('to · Sunday · makes 80 g'), findsOneWidget);
    expect(find.text('1 batch'), findsOneWidget);
    expect(find.text('no one, it’s made ahead'), findsOneWidget);
    expect(find.text('2 ingredients'), findsOneWidget);
    // Sunday 13 Sep and 180 days.
    expect(find.text('12 Mar'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel('More batches'));
    await _tap(tester, find.bySemanticsLabel('More batches'));
    expect(find.text('to · Sunday · makes 160 g'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FButton, 'Make on Sunday'));

    final batch = made.batches.single;
    expect(
      (batch.recipeId, batch.batches, batch.madeOn),
      ('spice', 2.0, _sunday),
    );
    expect(planner.recipeEntries, isEmpty);
    expect(find.text('AHEAD'), findsOneWidget);
    expect(find.text('2 batches'), findsOneWidget);
  });

  testWidgets('a recipe with servings is a meal first, and a batch one tap '
      'on', (tester) async {
    final made = FakeMadeBatchRepository();
    await _pump(tester, made: made, curry: false);
    await _tap(tester, find.text('nothing planned').last);
    await _tap(tester, find.text('Chicken Curry'));
    expect(find.widgetWithText(FButton, 'Add to Sunday'), findsOneWidget);
    await _tap(tester, find.text('Nobody eating it? Make a batch ahead'));
    await _tap(tester, find.text('Eat it as a meal instead'));
    expect(find.widgetWithText(FButton, 'Add to Sunday'), findsOneWidget);
    await _tap(tester, find.text('Nobody eating it? Make a batch ahead'));
    await _tap(tester, find.widgetWithText(FButton, 'Make on Sunday'));
    expect(made.batches.single.recipeId, 'curry');
  });

  testWidgets('the batch sheet goes back to the meal', (tester) async {
    final made = FakeMadeBatchRepository();
    await _pump(tester, made: made, curry: false);
    await _tap(tester, find.text('nothing planned').last);
    await _tap(tester, find.text('Garam Masala'));
    await _tap(tester, find.text('Eat it as a meal: set servings'));
    expect(find.widgetWithText(FButton, 'Add to Sunday'), findsOneWidget);
    expect(made.batches, isEmpty);
  });

  testWidgets('never below half a batch', (tester) async {
    await _pump(tester, made: FakeMadeBatchRepository([_jar()]));
    await _tap(tester, find.text('1 batch'));
    for (var i = 0; i < 4; i++) {
      await _tap(tester, find.bySemanticsLabel('Fewer batches'));
    }
    expect(find.text('½ batch'), findsOneWidget);
  });

  testWidgets(
    'the day’s row changes the batch, and takes it off with an Undo',
    (tester) async {
      final made = FakeMadeBatchRepository([_jar()]);
      await _pump(tester, made: made);
      await _tap(tester, find.text('1 batch'));
      await _tap(tester, find.bySemanticsLabel('More batches'));
      await _tap(tester, find.widgetWithText(FButton, 'Save'));
      expect(made.batches.single.batches, 1.5);
      expect(find.text('1½ batches'), findsOneWidget);

      await _tap(tester, find.bySemanticsLabel('Remove the batch'));
      expect(made.batches, isEmpty);
      expect(find.text('AHEAD'), findsNothing);
      await _undo(tester);
      expect(find.text('AHEAD'), findsOneWidget);
    },
  );

  for (final (name, at, width) in [
    ('Week', '/week', 402.0),
    ('Cook on a phone', '/cook', 402.0),
    ('Cook on a wide window', '/cook', 1440.0),
  ]) {
    testWidgets('$name opens the recipe at the batches being made', (
      tester,
    ) async {
      await _pump(
        tester,
        made: FakeMadeBatchRepository([_jar(batches: 2)]),
        at: at,
        curry: false,
        width: width,
      );
      await _tap(tester, find.text('Garam Masala'));
      expect(
        find.text('recipe spice week=2026-09-07&batches=2'),
        findsOneWidget,
      );
    });
  }

  testWidgets('the sheet takes it off its day too', (tester) async {
    final made = FakeMadeBatchRepository([_jar()]);
    await _pump(tester, made: made);
    await _tap(tester, find.text('1 batch'));
    await _tap(tester, find.text('Take it off Sunday'));
    expect(made.batches, isEmpty);
    expect(find.widgetWithText(FButton, 'Save'), findsNothing);
    await _undo(tester);
    expect(made.batches, hasLength(1));
  });

  testWidgets('the wide Week shows it on its day', (tester) async {
    await _pump(tester, made: FakeMadeBatchRepository([_jar()]), width: 1440);
    await _tap(tester, find.text('Garam Masala, made ahead'));
    expect(find.text('AHEAD'), findsOneWidget);
    expect(find.text('1 batch'), findsOneWidget);
  });

  for (final (name, width) in [('phone', 402.0), ('wide', 1440.0)]) {
    testWidgets('Cook on a $name: the batch is cooked for nobody, on its day', (
      tester,
    ) async {
      await _pump(
        tester,
        made: FakeMadeBatchRepository([_jar()]),
        at: '/cook',
        curry: false,
        width: width,
      );
      expect(find.text('Garam Masala'), findsOneWidget);
      expect(
        find.textContaining('made ahead, nobody eating it · makes 80 g'),
        findsOneWidget,
      );
      // Not made yet, so not on the shelf.
      expect(find.text('Made ahead'), findsNothing);
    });

    testWidgets('Cook on a $name: the curry takes the jar, till it’s all '
        'gone', (tester) async {
      final made = FakeMadeBatchRepository([
        _jar(madeOn: DateTime(2026, 9, 6)),
      ]);
      await _pump(tester, made: made, at: '/cook', width: width);
      const line =
          'Garam Masala, 8 g, from the jar you made on 6 Sep. Nothing to cook '
          'or buy.';
      expect(find.text(line), findsOneWidget);
      expect(find.text('Made ahead'), findsOneWidget);
      final jar = find.text('made 6 Sep · till 5 Mar');
      expect(
        tester.getTopLeft(jar).dx,
        tester.getTopLeft(find.text('Made ahead')).dx,
      );

      await _tap(tester, find.text('All gone'));
      expect(find.text('Made ahead'), findsNothing);
      expect(find.text(line), findsNothing);
      // Back to cooking a little for the curry.
      expect(find.textContaining('0.1'), findsWidgets);

      await _undo(tester);
      expect(find.text(line), findsOneWidget);
    });
  }

  group('what is left', () {
    // Friday's curry wants more than there is.
    JarCount low(MadeBatch jar) => JarCount(
      jar: jar,
      box: 0.05,
      uncounted: 1,
      coming: [
        JarMeal(
          day: DateTime(2026, 9, 8),
          title: 'Chicken Curry',
          batches: 0.025,
        ),
        JarMeal(
          day: DateTime(2026, 9, 11),
          title: 'Chicken Curry',
          batches: 0.1,
          short: 0.075,
        ),
      ],
    );

    MadeBatch jar({
      List<YieldDenomination> yields = const [
        (qty: 80, unit: g),
        (qty: 16, unit: tbsp),
      ],
    }) => MadeBatch(
      id: 'jar',
      recipeId: 'spice',
      title: 'Garam Masala',
      batches: 1,
      madeOn: DateTime(2026, 9, 6),
      keepsForDays: 180,
      yields: yields,
    );

    testWidgets('the row says it, what it is for, and what it is short for', (
      tester,
    ) async {
      final made = FakeMadeBatchRepository([jar()])..counts['jar'] = low;
      await _pump(tester, made: made, at: '/cook');
      for (final words in [
        'about 4 g left',
        'Fri needs 8 g · for Tue · 1 dish not counted',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
    });

    testWidgets('a tap puts it right, said either way', (tester) async {
      final made = FakeMadeBatchRepository([jar()]);
      await _pump(tester, made: made, at: '/cook');
      await _tap(tester, find.text('about 80 g left'));
      expect(find.text('What’s left'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '20');
      await tester.pumpAndSettle();
      // The same food in tablespoons.
      await _tap(tester, find.text('tbsp'));
      expect(find.widgetWithText(FTextField, '4'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '1/2');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(FButton, 'Save'));
      expect(made.said, [('jar', 1 / 32)]);
      expect(find.text('about 2.5 g left'), findsOneWidget);
    });

    testWidgets('nothing that is no amount can be saved', (tester) async {
      final made = FakeMadeBatchRepository([jar()]);
      await _pump(tester, made: made, at: '/cook');
      await _tap(tester, find.text('about 80 g left'));
      for (final text in ['', 'some', '-3']) {
        await tester.enterText(find.byType(EditableText), text);
        await tester.pumpAndSettle();
        await _tap(tester, find.widgetWithText(FButton, 'Save'));
      }
      expect(made.said, isEmpty);
      expect(find.text('What’s left'), findsOneWidget);
    });

    testWidgets('none left is all gone, with its Undo', (tester) async {
      final made = FakeMadeBatchRepository([jar()]);
      await _pump(tester, made: made, at: '/cook');
      await _tap(tester, find.text('about 80 g left'));
      await tester.enterText(find.byType(EditableText), '0');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(FButton, 'All gone'));
      expect(made.said, isEmpty);
      expect(find.text('Made ahead'), findsNothing);
      await _undo(tester);
      expect(find.text('about 80 g left'), findsOneWidget);
    });

    testWidgets('a recipe that does not say what it makes counts in batches', (
      tester,
    ) async {
      final made = FakeMadeBatchRepository([jar(yields: const [])]);
      await _pump(tester, made: made, at: '/cook');
      await _tap(tester, find.text('about 1 batch left'));
      expect(find.text('batches'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '½');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(FButton, 'Save'));
      expect(made.said, [('jar', 0.5)]);
    });
  });

  testWidgets('a jar past its date stays, and says so', (tester) async {
    await _pump(
      tester,
      made: FakeMadeBatchRepository([
        _jar(madeOn: DateTime(2026, 9), keeps: 3),
      ]),
      at: '/cook',
    );
    expect(find.text('made 1 Sep · past its date, 4 Sep'), findsOneWidget);
    expect(
      find.text(
        'Garam Masala, 8 g, from the jar you made on 1 Sep. It’s past its '
        'date.',
      ),
      findsOneWidget,
    );
  });
}
