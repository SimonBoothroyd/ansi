/// Sim smoke — NESTED RECIPES: a recipe as an ingredient (step 8.6): a
/// sub-recipe with a two-denomination yield set through the editor's MAKES
/// row → a component line taken from the picker's "Your recipes" section and
/// quantified in the batch-math sheet → the parent's recipe chip, the
/// target's "Used in · N" tab and the delete refusal that speaks the same
/// count → planned, so the Cook tab derives the component session and the
/// Shop tab picks up its ingredients with two-level provenance → then the
/// yield is un-stated and every derived number becomes the named gap, never
/// a `×1`.
///
/// Local gate `make test-sim FILE=nested`; CI runs it only on demand
/// (`sim.yml`). Needs the local backend running (`make db-up`) and the usual
/// `--dart-define`s.
library;

import 'package:ansi/features/recipes/presentation/component_quantity_sheet.dart'
    show ComponentQuantityEditor;
import 'package:ansi/features/recipes/presentation/recipe_chip.dart'
    show RecipeChip;
import 'package:ansi/features/recipes/presentation/recipe_editor_view.dart'
    show RecipeEditorView;
import 'package:ansi/features/recipes/presentation/recipe_header_form.dart'
    show ServesField;
import 'package:ansi/features/shopping/presentation/shopping_view.dart'
    show ShoppingView, shopChevronTargetKey, shopFoldKey;
import 'package:ansi/features/shopping/presentation/shopping_view_models.dart'
    show ShopFold;
import 'package:ansi/shared/unit_chip.dart' show UnitChip;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:integration_test/integration_test.dart';

import 'support/drive.dart';
import 'support/editor.dart';
import 'support/stack.dart';
import 'support/week.dart';

/// One MAKES slot's row in the editor (board frame h): `yield-1`/`yield-2`.
Finder yieldSlot(String slot) => find.byKey(ValueKey(slot));

/// Types [amount] into a MAKES slot's amount field. An empty string clears
/// the slot — which is how the yield is un-stated (D2).
Future<void> enterYieldAmount(
  WidgetTester tester,
  String slot,
  String amount,
) async {
  await scrollTo(tester, yieldSlot(slot));
  await tester.enterText(
    find
        .descendant(of: yieldSlot(slot), matching: find.byType(EditableText))
        .first,
    amount,
  );
  await tester.pumpAndSettle();
}

/// Clears the first MAKES amount with its ✕.
Future<void> clearYield(WidgetTester tester) async {
  await scrollTo(tester, yieldSlot('yield-1'));
  await tester.tap(
    find.descendant(
      of: yieldSlot('yield-1'),
      matching: find.byIcon(FLucideIcons.x),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps a MAKES slot's unit chip and leaves the pick sheet open for
/// inspection. The sheet lays its whole offer out in a `Wrap`, so a chip
/// below the fold is findable — it just has to be scrolled to before it can
/// be tapped.
Future<void> openYieldUnits(WidgetTester tester, String slot) async {
  await scrollTo(tester, yieldSlot(slot));
  await tester.tap(
    find.descendant(of: yieldSlot(slot), matching: find.byType(UnitChip)),
  );
  await tester.pumpAndSettle();
}

/// Picks [label] in a MAKES slot's unit sheet. `.last`: the sheet is a route
/// above the page, so its chip is later in the tree than the closed chip
/// showing the slot's current unit.
Future<void> pickYieldUnit(
  WidgetTester tester,
  String slot,
  String label,
) async {
  await openYieldUnits(tester, slot);
  final item = find.text(label).last;
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SmokeStack stack;

  setUpAll(() async => stack = await SmokeStack.start());
  tearDownAll(() => stack.dispose());

  testWidgets('nested recipes: yield → component line → plan → cook + shop', (
    tester,
  ) async {
    ignoreForuiSemanticsAssertion();
    final db = stack.db;
    await stack.openLibrary(tester);

    // ------------------------------------------------------------------------
    // 6a · THE SUB-RECIPE — what one batch makes, in two denominations.
    // ------------------------------------------------------------------------
    await startRecipe(tester, 'Romesco Aioli');

    // The MAKES row (board frame h): "makes 1 cup". Empty, it is a dashed
    // button; the row it opens starts on
    // `g`, so the amount and the unit are both set by hand — which is exactly
    // what an import leaves for a human when `yield_raw` isn't a plain
    // amount + unit (D9).
    await scrollTo(tester, find.byKey(const ValueKey('yield-1-add')));
    await tester.tap(find.byKey(const ValueKey('yield-1-add')));
    await tester.pumpAndSettle();
    await enterYieldAmount(tester, 'yield-1', '1');
    await pickYieldUnit(tester, 'yield-1', 'cup');

    // The second denomination, and the other-family lock on its selector: two
    // ways of saying ONE batch, never two numbers in one family (D2). The
    // empty slot names only the kinds of unit a cup is not.
    await scrollTo(tester, find.text('grams, pieces'));
    await tester.tap(find.text('grams, pieces'));
    await tester.pumpAndSettle();
    await openYieldUnits(tester, 'yield-2');
    expect(
      find.text('ml'),
      findsNothing,
      reason: 'the first slot is a volume — the second must not offer volumes',
    );
    expect(find.text('tbsp'), findsNothing);
    expect(
      find.text('kg'),
      findsWidgets,
      reason: 'the other families are open',
    );
    await tester.tap(find.text('g').last); // keep `g`, close the popover
    await tester.pumpAndSettle();
    await enterYieldAmount(tester, 'yield-2', '250');

    // A few real lines off the synced vocab. Olive Oil is deliberately shared
    // with the parent below: one shopping item, two levels of provenance.
    await addVocabLine(tester, 'almond', 'Almonds', '100');
    await addVocabLine(tester, 'red bell', 'Red Bell Pepper', '2');
    await addVocabLine(tester, 'olive oil', 'Olive Oil', '60');

    await saveRecipe(tester);
    // The hero meta row reads as one sentence in two pills (board frame b).
    expect(find.text('makes 1 cup'), findsOneWidget);
    expect(find.text('· 250 g'), findsOneWidget);

    // Both denominations survive the server round-trip — the migration's
    // "different family" CHECK accepts the pair, so the upload queue drains.
    await stack.waitForSyncRoundTrip(tester);
    final aioli = await db.get(
      'SELECT id, yield_qty, yield_unit, yield_qty_2, yield_unit_2 '
      "FROM recipe WHERE title = 'Romesco Aioli' AND deleted_at IS NULL",
    );
    expect(aioli['yield_qty'], 1);
    expect(aioli['yield_unit'], 'cup');
    expect(aioli['yield_qty_2'], 250);
    expect(aioli['yield_unit_2'], 'g');

    // ------------------------------------------------------------------------
    // 6b · THE PARENT — a component line through the picker's "Your recipes".
    // ------------------------------------------------------------------------
    await backFromRecipe(tester);
    await startRecipe(tester, 'Sausage Sliders');
    // A dish, so it says what it serves: the picker's Recent asks for that.
    await tester.tap(find.byKey(const ValueKey('serves-add')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ServesField),
        matching: find.byIcon(FLucideIcons.plus),
      ),
    );
    await tester.pumpAndSettle();
    await addVocabLine(tester, 'olive oil', 'Olive Oil', '2');

    await addComponentLine(
      tester,
      'romesco',
      'Romesco Aioli',
      hint: 'makes 1 cup',
    );
    // The picker row carried the yield as its hint, and the sheet that opened
    // is the batch-math one: the target's chip, its yields, and the live
    // conversion line (board frame d).
    expect(find.textContaining('your recipe'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(ComponentQuantityEditor),
        matching: find.byType(EditableText),
      ),
      '0.25',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('¼ cup = ¼ of a batch · makes 1 cup'),
      findsOneWidget,
      reason: 'the conversion line must read the batch math, live',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await saveRecipe(tester);

    // The saved line is a component in the D1 sense: the sub-recipe identity,
    // no ingredient, no measure — and it stays that way after the round trip
    // (the server's XOR + measure CHECKs accepted the write).
    final sliders = await db.get(
      "SELECT id FROM recipe WHERE title = 'Sausage Sliders' "
      'AND deleted_at IS NULL',
    );
    await stack.waitForSyncRoundTrip(tester);
    final component = await db.get(
      'SELECT li.quantity, li.unit, li.ingredient_id, li.sub_recipe_id, '
      'li.measure_id FROM recipe_line_item li '
      'JOIN ingredient_group g ON g.id = li.group_id '
      'WHERE g.recipe_id = ? AND li.sub_recipe_id IS NOT NULL '
      'AND li.deleted_at IS NULL',
      [sliders['id']],
    );
    expect(component['sub_recipe_id'], aioli['id']);
    expect(component['ingredient_id'], isNull);
    expect(component['measure_id'], isNull, reason: 'measures are ingredients');
    expect(component['quantity'], 0.25);
    expect(component['unit'], 'cup');

    // ------------------------------------------------------------------------
    // 6c · THE TWO FACES — the parent's chip, the target's "Used in" tab, and
    //      the delete refusal that speaks the same count (D5 · D7 · D9).
    // ------------------------------------------------------------------------
    // The v3 grammar is untouched; only the identity cell changed.
    expect(find.text('¼ cup'), findsOneWidget);
    expect(find.byType(RecipeChip), findsOneWidget);
    await tester.tap(find.byType(RecipeChip));
    await pumpUntilFound(tester, find.text('makes 1 cup'));

    // The aioli's own page, with the conditional third tab carrying its count.
    await tester.tap(find.text('Used in · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Sausage Sliders'), findsOneWidget);
    expect(
      find.text('¼ cup · ¼ of a batch'),
      findsOneWidget,
      reason: 'a "used in" row states the printed amount AND its share',
    );
    // The rows are real: this one pushes the parent.
    await tester.tap(find.text('Sausage Sliders'));
    await pumpUntilFound(tester, find.byType(RecipeChip));
    await backFromRecipe(tester);
    await pumpUntilFound(tester, find.text('makes 1 cup'));

    // Deleting a recipe something points at is refused, with the count (D5).
    await tester.tap(
      find.descendant(
        of: find.byType(FHeaderAction),
        matching: find.byIcon(FLucideIcons.ellipsis),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await pumpUntilFound(tester, find.text('Can’t delete this recipe'));
    expect(
      find.text('Used in 1 recipe (1 line). Change those lines first.'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(40, 300)); // dismiss the popover
    await tester.pumpAndSettle();
    final stillThere = await db.get(
      'SELECT deleted_at FROM recipe WHERE id = ?',
      [aioli['id']],
    );
    expect(stillThere['deleted_at'], isNull, reason: 'the refusal must hold');

    // ------------------------------------------------------------------------
    // 6d · THE PLAN — a component is a real derived session, and its
    //      ingredients flow into the list with two-level provenance (D3 · D4).
    // ------------------------------------------------------------------------
    await backToShell(tester);
    await tapTab(tester, FLucideIcons.calendarDays);
    // The lens's `Shared` became `Everyone` (D8); now there is no
    // mode to enter — `addMealOn` taps the day card's own add line (E5).
    await pumpUntilFound(tester, find.text('Everyone'));
    // Sunday, which is never past in this week: a dish whose day went by
    // unticked takes nothing from a jar (6e).
    await addMealOn(tester, 'Sunday', 'Sausage Sliders');

    await tapTab(tester, FLucideIcons.cookingPot);
    await pumpUntilFound(
      tester,
      find.text('Romesco Aioli · for Sausage Sliders'),
    );
    await scrollTo(tester, find.text('Romesco Aioli · for Sausage Sliders'));
    // Ready BY the demanding parent's cook day, denominated in batches.
    expect(find.text('Cook by Sun'), findsOneWidget);
    expect(find.text('×¼ batch'), findsOneWidget);
    expect(
      find.text(
        'covers Sausage Sliders · cook Sun · makes 1 cup, you need '
        '¼',
      ),
      findsOneWidget,
    );

    await tapTab(tester, FLucideIcons.shoppingBasket);
    await pumpUntilFound(tester, find.byKey(ShoppingView.rootKey));
    // The component LINE never becomes an item (you buy almonds, not aioli) —
    // the aioli's own lines do, through the derived session.
    await scrollTo(tester, find.text('Almonds'));
    expect(find.text('Romesco Aioli'), findsNothing);
    // Each row's breakdown is folded behind its chevron: open the two read.
    for (final name in ['Almonds', 'Olive Oil']) {
      final row = await db.get(
        'SELECT id FROM ingredient WHERE canonical_name = ? '
        'AND deleted_at IS NULL',
        [name],
      );
      final chevron = find.byKey(shopChevronTargetKey(row['id']! as String));
      await scrollTo(tester, chevron);
      await tester.tap(chevron);
      await tester.pumpAndSettle();
    }
    expect(
      find.text('Romesco Aioli · for Sausage Sliders · cook Sun'),
      findsWidgets,
      reason: 'the nested contribution names both levels',
    );
    // Olive Oil is on both levels, so its breakdown carries both segments.
    await scrollTo(tester, find.text('Olive Oil'));
    final oilRow = find
        .ancestor(of: find.text('Olive Oil'), matching: find.byType(Column))
        .first;
    expect(
      find.descendant(of: oilRow, matching: find.text('Sausage Sliders')),
      findsOneWidget,
      reason: "the parent's own line reads as it always has",
    );
    expect(
      find.descendant(
        of: oilRow,
        matching: find.text('Romesco Aioli · for Sausage Sliders · cook Sun'),
      ),
      findsOneWidget,
    );

    // ------------------------------------------------------------------------
    // 6e · MADE AHEAD — a batch on Monday with nobody eating it answers
    //      Sunday's line; all gone, or taken off its day, Sunday cooks for
    //      itself again.
    // ------------------------------------------------------------------------
    await tapTab(tester, FLucideIcons.calendarDays);
    // The Week is where it was left, on Sunday, its lens scrolled away.
    await pumpUntilFound(tester, find.text('Sunday'));
    await pickOn(tester, 'Monday', 'Romesco Aioli');
    // It says no servings, so the batch leads.
    expect(find.text('no one, it’s made ahead'), findsOneWidget);
    await tester.tap(find.text('Make on Monday'));
    await pumpUntilFound(tester, find.text('AHEAD'));

    await tapTab(tester, FLucideIcons.cookingPot);
    final jarLine = find.textContaining('Romesco Aioli, ¼ cup, from the jar');
    await pumpUntilFound(tester, find.text('Make Mon'));
    await scrollTo(tester, jarLine);
    expect(find.text('×¼ batch'), findsNothing);

    // Accepted by the server, and still there once it has synced back.
    await stack.waitForSyncRoundTrip(tester);
    final batch = await db.get(
      'SELECT batches, gone_at FROM made_batch WHERE recipe_id = ? '
      'AND deleted_at IS NULL',
      [aioli['id']],
    );
    expect(batch['batches'], 1);
    expect(batch['gone_at'], isNull);

    // All of it is left: Sunday is still to come. Down to 2 tbsp of the cup,
    // Sunday's quarter cup is short, on Cook and on Shop.
    await scrollTo(tester, find.text('about 1 cup left'));
    await tester.tap(find.text('about 1 cup left'));
    await pumpUntilFound(tester, find.text('What’s left'));
    await tester.enterText(find.byKey(const ValueKey('jar-left')), '1/8');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await pumpUntilFound(tester, find.text('about ⅛ cup left'));
    await scrollTo(tester, find.textContaining('Only about ⅛ cup left.'));
    await stack.waitForSyncRoundTrip(tester);
    final change = await db.get(
      'SELECT batches FROM made_batch_change WHERE deleted_at IS NULL',
    );
    expect(change['batches'], closeTo(-0.875, 1e-9));
    await tapTab(tester, FLucideIcons.shoppingBasket);
    final fold = find.byKey(shopFoldKey(ShopFold.notes));
    await pumpUntilFound(tester, find.byKey(ShoppingView.rootKey));
    await scrollTo(tester, fold);
    final short = find.textContaining('about ⅛ cup short of Romesco Aioli');
    await tester.tap(fold);
    await pumpUntilFound(tester, short);
    // Folded again: the visit remembers it, and what follows opens it.
    await scrollTo(tester, fold);
    await tester.tap(fold);
    await pumpUntilGone(tester, short);
    await tapTab(tester, FLucideIcons.cookingPot);

    await scrollTo(tester, find.text('All gone'));
    await tester.tap(find.text('All gone'));
    await pumpUntilGone(tester, find.text('Made ahead'));
    await tester.tap(find.text('Undo'));
    await pumpUntilFound(tester, find.text('Made ahead'));
    await pumpUntilGone(tester, find.text('Undo'));

    await tapTab(tester, FLucideIcons.calendarDays);
    await pumpUntilFound(tester, find.text('AHEAD'));
    // Monday has nothing else to take off.
    final remove = find.descendant(
      of: dayCard('Monday'),
      matching: find.byIcon(FLucideIcons.minus),
    );
    await scrollTo(tester, remove);
    await tester.tap(remove);
    await pumpUntilGone(tester, find.text('AHEAD'));
    await pumpUntilGone(tester, find.text('Undo'));

    // ------------------------------------------------------------------------
    // 6f · THE HONEST GAP — un-state the yield and the derived numbers go away
    //      rather than turning into a ×1 (D2 · D3 · D4).
    // ------------------------------------------------------------------------
    await tapTab(tester, FLucideIcons.library);
    await pumpUntilFound(tester, find.text('Our Cookbook'));
    await scrollTo(tester, find.text('Romesco Aioli'));
    await tester.tap(find.text('Romesco Aioli'));
    await pumpUntilFound(tester, find.text('makes 1 cup'));
    await editRecipeFromPage(tester);
    // Clearing the first moves the second up into its place, so the pair the
    // migration's CHECK pins is never half-stated; the same ✕ clears that too.
    await clearYield(tester);
    await clearYield(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    // The sliders measure their line against this, so Save asks.
    await pumpUntilFound(tester, find.text('Save anyway'));
    await tester.tap(find.text('Save anyway'));
    await pumpUntilGone(tester, find.byType(RecipeEditorView));
    await tester.pumpAndSettle();

    expect(find.text('makes 1 cup'), findsNothing);
    expect(find.text('· 250 g'), findsNothing);
    await stack.waitForSyncRoundTrip(tester);
    final cleared = await db.get(
      'SELECT yield_qty, yield_unit, yield_qty_2, yield_unit_2 FROM recipe '
      'WHERE id = ?',
      [aioli['id']],
    );
    expect(cleared['yield_qty'], isNull);
    expect(cleared['yield_unit'], isNull);
    expect(cleared['yield_qty_2'], isNull);
    expect(cleared['yield_unit_2'], isNull);

    // The Cook tab: the session becomes a NAMED GAP. Never a ×1 — assuming one
    // batch is exactly the invented number this app refuses.
    await backToShell(tester);
    await tapTab(tester, FLucideIcons.cookingPot);
    await pumpUntilFound(
      tester,
      find.text('Romesco Aioli doesn’t say how much it makes'),
    );
    await scrollTo(tester, find.text('Romesco Aioli · for Sausage Sliders'));
    expect(find.text('yield not set'), findsOneWidget);
    expect(find.text('no scale'), findsOneWidget);
    expect(find.text('Set the yield'), findsOneWidget);
    // The one number a gap CAN state is what the demanding line printed —
    // unscaled, unconverted, quoted from the page (frame f).
    expect(
      find.text(
        'covers Sausage Sliders · cook Sun · the line asks for '
        '¼ cup',
      ),
      findsOneWidget,
    );
    expect(find.text('×¼ batch'), findsNothing);
    expect(find.text('×1 batch'), findsNothing);

    // The Shop tab: the unresolved component contributes NOTHING, and the
    // parent says so rather than leaving the list quietly short (D4).
    await tapTab(tester, FLucideIcons.shoppingBasket);
    await pumpUntilFound(tester, find.byKey(ShoppingView.rootKey));
    // The plan's notes are folded behind one amber line; open it.
    final notes = find.byKey(shopFoldKey(ShopFold.notes));
    await scrollTo(tester, notes);
    await tester.tap(notes);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('1 component unresolved · see Cook'));
    expect(find.text('SAUSAGE SLIDERS'), findsOneWidget);
    expect(
      find.text('Romesco Aioli · for Sausage Sliders · cook Sun'),
      findsNothing,
      reason: 'an unresolved component contributes nothing — never a guess',
    );
    expect(find.text('Almonds'), findsNothing);
  });
}
