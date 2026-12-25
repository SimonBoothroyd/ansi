/// Planning a dish that says no servings: the sheet asks for them, and Add
/// works either way (plan 0075).
library;

import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/cook_plan/data/cook_plan_providers.dart';
import 'package:ansi/features/planning/data/planning_providers.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/confirm_meal_sheet.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import '../../helpers/fake_cook_plan_repository.dart';
import '../../helpers/fake_leftover_repository.dart';
import '../../helpers/fake_planning_repository.dart';
import '../../helpers/fake_recipe_repository.dart';
import '../../helpers/fake_week_variant_repository.dart';
import '../../helpers/forui_semantics.dart';
import '../../helpers/pump_app.dart';

Future<(FakePlanningRepository, FakeRecipeRepository)> _open(
  WidgetTester tester, {
  double? servings,
}) async {
  filterForuiSemanticsAssertions();
  tester.view.physicalSize = const Size(402, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dish = RecipeSummary(
    id: 'r',
    title: 'Beef mince',
    servingsBase: servings,
  );
  final planner = FakePlanningRepository(const [
    Member(id: 'm1', displayName: 'Ada'),
  ]);
  final recipes = FakeRecipeRepository(
    summaries: [dish],
    recipe: Recipe(id: 'r', title: 'Beef mince', servingsBase: servings),
  );
  await tester.pumpWidget(
    routedHost(
      initial: '/',
      routes: {
        '/': (context, _) => Builder(
          builder: (context) => GestureDetector(
            onTap: () => showConfirmMealSheet(
              context,
              weekStart: DateTime.utc(2026, 8, 31),
              dayOfWeek: 1,
              slot: 'Dinner',
              target: RecipeMeal(dish),
            ),
            child: const Text('open'),
          ),
        ),
      },
      overrides: [
        weekShapeProvider.overrideWithValue(WeekShape.monday),
        planningRepositoryProvider.overrideWithValue(planner),
        cookPlanRepositoryProvider.overrideWithValue(FakeCookPlanRepository()),
        leftoverRepositoryProvider.overrideWithValue(FakeLeftoverRepository()),
        weekVariantRepositoryProvider.overrideWithValue(
          FakeWeekVariantRepository(),
        ),
        recipeRepositoryProvider.overrideWithValue(recipes),
      ],
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (planner, recipes);
}

Future<void> _add(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FButton, 'Add to Tuesday'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('what is said is kept on the recipe, then the meal is added', (
    tester,
  ) async {
    final (planner, recipes) = await _open(tester);
    expect(
      find.textContaining('Beef mince doesn’t say how many it serves.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('serves-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(FLucideIcons.plus).first);
    await tester.pumpAndSettle();
    await _add(tester);
    expect(recipes.served, (id: 'r', servings: 2.0));
    expect(planner.recipeEntries, hasLength(1));
  });

  testWidgets('left unsaid, the meal is added and the recipe is not touched', (
    tester,
  ) async {
    final (planner, recipes) = await _open(tester);
    await _add(tester);
    expect(recipes.served, isNull);
    expect(planner.recipeEntries, hasLength(1));
  });

  testWidgets('a dish that says its servings is not asked', (tester) async {
    await _open(tester, servings: 4);
    expect(find.byKey(const ValueKey('serves-add')), findsNothing);
    expect(find.textContaining('doesn’t say how many'), findsNothing);
  });
}
