/// The recipe page of a recipe that does not say what it serves: the scaler
/// counts batches, takes an amount of what one makes, and no `serves` is said.
library;

import 'dart:async';

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:ansi/features/recipes/presentation/recipe_view.dart';
import 'package:ansi/features/recipes/presentation/recipe_view_models.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/fake_recipe_repository.dart';
import '../../helpers/forui_semantics.dart';
import '../../helpers/pump_app.dart';

const _spice = Recipe(
  id: 'r1',
  title: 'Garam Masala',
  servingsBase: null,
  yieldQty: 80,
  yieldUnit: g,
  steps: ['Toast and grind.'],
  groups: [
    IngredientGroup(
      id: 'g1',
      items: [
        LineItem(
          id: 'l1',
          ingredientId: 'i-cumin',
          ingredientName: 'Cumin',
          unit: g,
          quantity: 30,
        ),
      ],
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  double? arrival,
  double? batches,
  Recipe recipe = _spice,
}) async {
  filterForuiSemanticsAssertions();
  await tester.pumpWidget(
    routedHost(
      initial: '/recipes/r1',
      overrides: [
        recipeRepositoryProvider.overrideWithValue(
          FakeRecipeRepository(recipe: recipe),
        ),
      ],
      expose: (_) {},
      routes: {
        '/recipes/:id': (_, _) => RecipeView(
          recipeId: 'r1',
          arrivalServings: arrival,
          arrivalBatches: batches,
        ),
      },
    ),
  );
  await tester.pumpAndSettle();
}

double? _held(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(RecipeView)),
).read(recipeServingsProvider('r1'));

Future<void> _type(WidgetTester tester, String from, String text) async {
  await tester.ensureVisible(find.text(from));
  await tester.tap(find.text(from));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(EditableText).last, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens at one batch and says nothing of servings', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('1 batch'), findsOneWidget);
    expect(find.textContaining('serving'), findsNothing);
    expect(find.textContaining('serves'), findsNothing);
    expect(find.text('makes 80 g'), findsOneWidget);
  });

  testWidgets('servings asked for on arrival mean nothing to it', (
    tester,
  ) async {
    await _pump(tester, arrival: 6);
    expect(find.text('1 batch'), findsOneWidget);
    expect(_held(tester), isNull);
  });

  testWidgets('opens at the batches being made', (tester) async {
    await _pump(tester, batches: 2);
    expect(find.text('2 batches'), findsOneWidget);
    expect(_held(tester), 2);
    expect(find.textContaining('60'), findsWidgets);
  });

  testWidgets('and a dish with servings made ahead opens at those batches', (
    tester,
  ) async {
    await _pump(tester, batches: 2, recipe: _spice.copyWith(servingsBase: 4));
    expect(find.text('8 servings'), findsOneWidget);
  });

  testWidgets('takes an amount of what a batch makes', (tester) async {
    await _pump(tester);
    await _type(tester, '1 batch', '160 g');
    expect(find.text('2 batches'), findsOneWidget);
    expect(_held(tester), 2);
    expect(find.textContaining('60'), findsWidgets);
  });

  testWidgets('and leaves the count alone at one it cannot measure', (
    tester,
  ) async {
    await _pump(tester);
    await _type(tester, '1 batch', '2 cups');
    expect(find.text('1 batch'), findsOneWidget);
    expect(_held(tester), isNull);
  });

  testWidgets('a count held in batches is let go when servings are said', (
    tester,
  ) async {
    filterForuiSemanticsAssertions();
    final recipes = _LiveRecipe();
    addTearDown(recipes.changes.close);
    await tester.pumpWidget(
      routedHost(
        initial: '/recipes/r1',
        overrides: [recipeRepositoryProvider.overrideWithValue(recipes)],
        expose: (_) {},
        routes: {'/recipes/:id': (_, _) => const RecipeView(recipeId: 'r1')},
      ),
    );
    recipes.changes.add(_spice);
    await tester.pumpAndSettle();
    ProviderScope.containerOf(
      tester.element(find.byType(RecipeView)),
    ).read(recipeServingsProvider('r1').notifier).set(3);
    await tester.pumpAndSettle();
    expect(find.text('3 batches'), findsOneWidget);

    // Three batches is not three servings.
    recipes.changes.add(_spice.copyWith(servingsBase: 4));
    await tester.pumpAndSettle();
    expect(_held(tester), isNull);
    expect(find.text('4 servings'), findsOneWidget);
  });
}

/// A recipe that changes under the page.
class _LiveRecipe extends FakeRecipeRepository {
  final changes = StreamController<Recipe?>.broadcast();

  @override
  Stream<Recipe?> watchRecipe(String id) => changes.stream;
}
