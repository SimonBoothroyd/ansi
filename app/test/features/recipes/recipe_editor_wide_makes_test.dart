/// The wide header's MAKES cell at the narrowest pane it is drawn in, in the
/// real faces: every amount, its unit and its ✕ fit, and no add label is cut.
library;

import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/books/data/book_providers.dart';
import 'package:ansi/features/ingredients/data/ingredient_providers.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/editor_harness.dart';
import '../../helpers/fonts.dart';
import '../../helpers/forui_semantics.dart';

void main() {
  setUpAll(loadAnsiFonts);

  // 1024 less the 64 px rail is the pane; the harness draws no rail.
  Future<void> pump(WidgetTester tester, Recipe recipe) async {
    filterForuiSemanticsAssertions();
    tester.view.physicalSize = const Size(1024, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.only(left: 64),
          child: hostEditor('1', [
            recipeRepositoryProvider.overrideWithValue(FakeRecipeRepo(recipe)),
            ingredientRepositoryProvider.overrideWithValue(
              const FakeIngredientRepo(),
            ),
            bookRepositoryProvider.overrideWithValue(FakeBookRepo()),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SHELF LIFE'), findsOneWidget);
  }

  void whole(WidgetTester tester, String label) => expect(
    tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines,
    isFalse,
    reason: '“$label” is cut',
  );

  testWidgets('two amounts in the widest units fit their rows', (tester) async {
    await pump(
      tester,
      importedRecipe.copyWith(
        yieldQty: 1250,
        yieldUnit: g,
        yieldQty2: 16,
        yieldUnit2: pieces,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the add labels are whole', (tester) async {
    await pump(
      tester,
      importedRecipe.copyWith(
        servingsBase: null,
        yieldQty: null,
        yieldUnit: null,
      ),
    );
    whole(tester, 'servings');
    whole(tester, 'grams, cups, pieces');
  });
}
