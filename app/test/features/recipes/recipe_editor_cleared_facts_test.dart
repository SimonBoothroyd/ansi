/// A Save that clears a fact something else needs asks first: SERVES a planned
/// meal is scaled by, MAKES another recipe's line is measured against. It
/// never refuses (plan 0075).
library;

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/books/data/book_providers.dart';
import 'package:ansi/features/ingredients/data/ingredient_providers.dart';
import 'package:ansi/features/planning/data/planning_providers.dart';
import 'package:ansi/features/planning/domain/planning_repository.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:ansi/features/recipes/domain/recipe_repository.dart';
import 'package:ansi/features/recipes/presentation/component_format.dart';
import 'package:ansi/features/recipes/presentation/recipe_header_form.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/editor_harness.dart';
import '../../helpers/fake_planning_repository.dart';
import '../../helpers/forui_semantics.dart';

/// A Tuesday.
final _today = DateTime(2026, 9, 1, 18);

final _spice = importedRecipe.copyWith(
  servingsBase: 4,
  yieldQty: 80,
  yieldUnit: g,
);

final NextMeal _thursday = (day: DateTime.utc(2026, 9, 3), mealSlot: 'Dinner');

const _curryUse = RecipeUse(
  lineId: 'l1',
  recipeId: 'r-curry',
  title: 'Beef Curry',
  unit: g,
  quantity: 20,
  amount: ResolvedComponentAmount(0.25),
);

Future<FakeRecipeRepo> _open(
  WidgetTester tester, {
  Recipe? recipe,
  NextMeal? planned,
  List<RecipeUse> uses = const [],
}) async {
  filterForuiSemanticsAssertions();
  tallSurface(tester);
  final repo = FakeRecipeRepo(recipe ?? _spice, uses: uses);
  await tester.pumpWidget(
    hostEditor('1', [
      recipeRepositoryProvider.overrideWithValue(repo),
      planningRepositoryProvider.overrideWithValue(
        FakePlanningRepository()..nextMeal = planned,
      ),
      clockProvider.overrideWithValue(() => _today),
      ingredientRepositoryProvider.overrideWithValue(
        const FakeIngredientRepo(),
      ),
      bookRepositoryProvider.overrideWithValue(FakeBookRepo()),
    ]),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _clearServes(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('serves-clear')));
  await tester.pumpAndSettle();
}

Future<void> _clearMakes(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const ValueKey('yield-1')),
      matching: find.byType(ClearFactButton),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('SERVES cleared on a planned recipe', () {
    testWidgets('names the meal, and Keep puts the servings back and saves', (
      tester,
    ) async {
      final repo = await _open(tester, planned: _thursday);
      await _clearServes(tester);
      await tapSave(tester);

      expect(find.text('Save without servings?'), findsOneWidget);
      expect(
        find.text(
          'This is planned for Thursday dinner. Without servings, '
          'Cook can’t work out how much to make.',
        ),
        findsOneWidget,
      );
      expect(repo.saved, isEmpty);

      await tester.tap(find.text('Keep 4 servings'));
      await tester.pumpAndSettle();
      expect(repo.saved.single.servingsBase, 4);
    });

    testWidgets('Save anyway saves it with none', (tester) async {
      final repo = await _open(tester, planned: _thursday);
      await _clearServes(tester);
      await tapSave(tester);
      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      expect(repo.saved.single.servingsBase, isNull);
    });

    testWidgets('dismissed, nothing is saved and the edit stands', (
      tester,
    ) async {
      final repo = await _open(tester, planned: _thursday);
      await _clearServes(tester);
      await tapSave(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Save without servings?'), findsNothing);
      expect(repo.saved, isEmpty);
      expect(find.byKey(const ValueKey('serves-add')), findsOneWidget);
    });
  });

  testWidgets('nothing planned: Save asks nothing', (tester) async {
    final repo = await _open(tester);
    await _clearServes(tester);
    await tapSave(tester);
    expect(repo.saved.single.servingsBase, isNull);
  });

  testWidgets('planned but not cleared: Save asks nothing', (tester) async {
    final repo = await _open(tester, planned: _thursday);
    await tapSave(tester);
    expect(repo.saved.single.servingsBase, 4);
  });

  testWidgets('a recipe that opened with none is not asked about', (
    tester,
  ) async {
    final repo = await _open(
      tester,
      recipe: _spice.copyWith(servingsBase: null),
      planned: _thursday,
    );
    await tapSave(tester);
    expect(repo.saved.single.servingsBase, isNull);
  });

  group('MAKES cleared under another recipe’s line', () {
    testWidgets('names the recipe, and Keep puts the amount back', (
      tester,
    ) async {
      final repo = await _open(tester, uses: const [_curryUse]);
      await _clearMakes(tester);
      await tapSave(tester);
      expect(find.text('Save without “makes 80 g”?'), findsOneWidget);
      expect(
        find.textContaining('Beef Curry uses 20 g of this.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep 80 g'));
      await tester.pumpAndSettle();
      expect(repo.saved.single.yieldQty, 80);
    });

    testWidgets('Save anyway saves it with none', (tester) async {
      final repo = await _open(tester, uses: const [_curryUse]);
      await _clearMakes(tester);
      await tapSave(tester);
      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      expect(repo.saved.single.yields, isEmpty);
    });

    testWidgets('a line said in batches needs no MAKES', (tester) async {
      final repo = await _open(
        tester,
        uses: const [
          RecipeUse(
            lineId: 'l1',
            recipeId: 'r-curry',
            title: 'Beef Curry',
            unit: batches,
            quantity: 1,
            amount: ResolvedComponentAmount(1),
          ),
        ],
      );
      await _clearMakes(tester);
      await tapSave(tester);
      expect(repo.saved, hasLength(1));
    });
  });

  test('a planned meal is named by its day inside a week, then its date', () {
    String said(int day, [int month = 9]) => plannedMealWords((
      day: DateTime.utc(2026, month, day),
      mealSlot: 'Dinner',
    ), today: _today);
    expect(said(1), 'today’s dinner');
    expect(said(2), 'Wednesday dinner');
    expect(said(7), 'Monday dinner');
    expect(said(8), 'dinner on 8 Sep');
  });

  test('more than one recipe is counted', () {
    expect(
      yieldsNeededWords(const [
        _curryUse,
        RecipeUse(
          lineId: 'l2',
          recipeId: 'r-stew',
          title: 'Stew',
          unit: g,
          quantity: 10,
          amount: ResolvedComponentAmount(0.125),
        ),
      ]),
      'Beef Curry and 1 other recipe use this. Without what a batch makes, '
      'Cook can’t work out how much that is.',
    );
  });
}
