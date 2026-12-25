/// The seam plan 0025 #4 pins: ONE header form, TWO hosts. The form declares
/// its section list once (`kRecipeHeaderSections`), and both hosts — the
/// editor's notifier and the import review's controller — are asserted to
/// render every entry, so a section added to one cannot silently miss the
/// other (which is exactly how the review came to lack shelf life). The
/// host-contract half runs every setter against both hosts and reads the
/// result back off the `Recipe` each exposes.
// The pumped ProviderScope IS the root scope of each test's tree.
// ignore_for_file: scoped_providers_should_specify_dependencies
library;

import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/core/units/recipe_measure.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/books/data/book_providers.dart';
import 'package:ansi/features/books/domain/book.dart';
import 'package:ansi/features/import/data/import_providers.dart';
import 'package:ansi/features/import/domain/import_repository.dart';
import 'package:ansi/features/import/domain/reconciliation_payload.dart';
import 'package:ansi/features/import/presentation/import_view_models.dart';
import 'package:ansi/features/ingredients/data/ingredient_providers.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/component_math.dart';
import 'package:ansi/features/recipes/presentation/recipe_header_form.dart';
import 'package:ansi/features/recipes/presentation/recipe_view_models.dart';
import 'package:ansi/shared/inline_amount_field.dart';
import 'package:ansi/shared/unit_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/editor_harness.dart';
import '../../helpers/fake_book_repository.dart';
import '../../helpers/fake_import_repository.dart';
import '../../helpers/fake_ingredient_repository.dart';
import '../../helpers/fake_measure_repository.dart';
import '../../helpers/forui_semantics.dart';

const _books = [
  Book(id: 'b1', name: 'Our Cookbook'),
  Book(id: 'b2', name: 'Weeknights'),
];

/// A container holding both hosts over the same fakes, so the two halves of
/// every test below run against the same world.
ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [
      recipeRepositoryProvider.overrideWithValue(FakeRecipeRepo(null)),
      ingredientRepositoryProvider.overrideWithValue(
        const ReadOnlyIngredientRepo(),
      ),
      measureRepositoryProvider.overrideWithValue(FakeMeasureRepo()),
      bookRepositoryProvider.overrideWithValue(
        const FakeBookRepository(_books),
      ),
      importRepositoryProvider.overrideWithValue(
        FakeImportRepo(
          const ReconciliationPayload(
            title: 'Weeknight Curry',
            servingsBase: 4,
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<RecipeHeaderHost> _editorHost(ProviderContainer container) async {
  // Held for the test's life: the editor is autoDispose, and a host that
  // vanished between two setters would be the test's bug, not the seam's.
  container.listen(recipeEditorProvider(null), (_, _) {});
  await container.read(recipeEditorProvider(null).future);
  return container.read(recipeEditorProvider(null).notifier);
}

Future<RecipeHeaderHost> _importHost(ProviderContainer container) async {
  container.listen(importControllerProvider, (_, _) {});
  final controller = container.read(importControllerProvider.notifier);
  await controller.startImport(const ImportFromUrl('x'));
  return controller;
}

/// Both hosts, by name, so a failure says which one dropped a section.
final _hosts = <String, Future<RecipeHeaderHost> Function(ProviderContainer)>{
  'the recipe editor': _editorHost,
  'the import review': _importHost,
};

Widget _form(ProviderContainer container, RecipeHeaderHost host) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: FTheme(
          data: ansiThemeData(),
          child: FScaffold(
            // Rebuilt on every edit, as both hosts' screens are.
            child: Consumer(
              builder: (context, ref, _) {
                ref
                  ..watch(recipeEditorProvider(null))
                  ..watch(importControllerProvider);
                return ListView(children: [RecipeHeaderForm(host: host)]);
              },
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('a yield row is one run: the control and its remove glyph are '
      'the same height', (tester) async {
    filterForuiSemanticsAssertions();
    tallSurface(tester);
    final container = _container();
    final host = await _editorHost(container);
    host.setYields([(qty: 250, unit: g), (qty: 16, unit: tbsp)]);
    await tester.pumpWidget(_form(container, host));
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('yield-2'));
    for (final part in [
      find.descendant(of: row, matching: find.byType(FTextField)),
      find.descendant(of: row, matching: find.byType(UnitChip)),
      find.descendant(of: row, matching: find.byType(ClearFactButton)),
    ]) {
      expect(
        tester.getSize(part.first).height,
        kInlineControlHeight,
        reason: part.describeMatch(Plurality.one),
      );
    }
  });

  group('SERVES, on', () {
    for (final MapEntry(key: name, value: hostOf) in _hosts.entries) {
      testWidgets('$name: ✕ clears it, + servings adds it back', (
        tester,
      ) async {
        filterForuiSemanticsAssertions();
        tallSurface(tester);
        final container = _container();
        final host = await hostOf(container);
        host.setServings(4);
        await tester.pumpWidget(_form(container, host));
        await tester.pumpAndSettle();
        expect(find.text('+ servings'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('serves-clear')));
        await tester.pumpAndSettle();
        expect(host.header.servingsBase, isNull);
        expect(find.byKey(const ValueKey('serves-clear')), findsNothing);

        await tester.tap(find.byKey(const ValueKey('serves-add')));
        await tester.pumpAndSettle();
        expect(host.header.servingsBase, 1);
        expect(find.byKey(const ValueKey('serves-add')), findsNothing);
      });
    }
  });

  group('MAKES', () {
    Finder amount(String slot) => find.descendant(
      of: find.byKey(ValueKey(slot)),
      matching: find.byType(EditableText),
    );
    Finder clear(String slot) => find.descendant(
      of: find.byKey(ValueKey(slot)),
      matching: find.byType(ClearFactButton),
    );
    String typed(WidgetTester tester, String slot) =>
        tester.widget<EditableText>(amount(slot)).controller.text;

    Future<RecipeHeaderHost> pump(
      WidgetTester tester,
      List<YieldDenomination> yields,
    ) async {
      filterForuiSemanticsAssertions();
      tallSurface(tester);
      final container = _container();
      final host = await _editorHost(container);
      host.setYields(yields);
      await tester.pumpWidget(_form(container, host));
      await tester.pumpAndSettle();
      return host;
    }

    testWidgets('each amount has its own row, the second led by =', (
      tester,
    ) async {
      await pump(tester, const [(qty: 250, unit: g), (qty: 16, unit: tbsp)]);
      final first = tester.getRect(find.byKey(const ValueKey('yield-1')));
      final second = tester.getRect(find.byKey(const ValueKey('yield-2')));
      expect(second.top, greaterThanOrEqualTo(first.bottom));
      expect(second.left, first.left);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('yield-2')),
          matching: find.byKey(const ValueKey('yield-equals')),
        ),
        findsOneWidget,
      );
      expect(clear('yield-1'), findsOneWidget);
      expect(clear('yield-2'), findsOneWidget);
    });

    testWidgets('clearing the first moves the second up, amount and all', (
      tester,
    ) async {
      final host = await pump(tester, const [
        (qty: 250, unit: g),
        (qty: 16, unit: tbsp),
      ]);
      await tester.tap(clear('yield-1'));
      await tester.pumpAndSettle();
      expect(host.header.yields, [(qty: 16.0, unit: tbsp)]);
      expect(typed(tester, 'yield-1'), '16');
      expect(find.byKey(const ValueKey('yield-2')), findsNothing);
      expect(find.text('grams, pieces'), findsOneWidget);
    });

    testWidgets('retyping the first keeps its place while it is blank', (
      tester,
    ) async {
      final host = await pump(tester, const [
        (qty: 250, unit: g),
        (qty: 16, unit: tbsp),
      ]);
      await tester.enterText(amount('yield-1'), '');
      await tester.pumpAndSettle();
      expect(typed(tester, 'yield-1'), '');
      expect(typed(tester, 'yield-2'), '16');
      await tester.enterText(amount('yield-1'), '300');
      await tester.pumpAndSettle();
      expect(host.header.yields, [
        (qty: 300.0, unit: g),
        (qty: 16.0, unit: tbsp),
      ]);
    });

    testWidgets('empty, it is one dashed button that opens an amount to type', (
      tester,
    ) async {
      final host = await pump(tester, const []);
      expect(find.byKey(const ValueKey('yield-1')), findsNothing);
      expect(find.byKey(const ValueKey('yield-2-add')), findsNothing);
      expect(find.byKey(const ValueKey('yield-equals')), findsNothing);

      await tester.tap(find.text('grams, cups, pieces'));
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(amount('yield-1'));
      expect(field.focusNode.hasFocus, isTrue);
      // Nothing is stated by opening it, and a second needs a first.
      expect(host.header.yields, isEmpty);
      expect(find.byKey(const ValueKey('yield-2-add')), findsNothing);

      await tester.enterText(amount('yield-1'), '80');
      await tester.pumpAndSettle();
      expect(host.header.yields, [(qty: 80.0, unit: g)]);

      await tester.tap(clear('yield-1'));
      await tester.pumpAndSettle();
      expect(host.header.yields, isEmpty);
      expect(find.text('grams, cups, pieces'), findsOneWidget);
    });

    testWidgets('put back from outside, the rows follow', (tester) async {
      final host = await pump(tester, const [(qty: 80, unit: g)]);
      await tester.tap(clear('yield-1'));
      await tester.pumpAndSettle();
      host.setYields(const [(qty: 80, unit: g)]);
      await tester.pumpAndSettle();
      expect(typed(tester, 'yield-1'), '80');
    });

    for (final (unit, label) in [
      (g, 'cups, pieces'),
      (cup, 'grams, pieces'),
      (pieces, 'grams, cups'),
    ]) {
      testWidgets('beside ${unit.label}, the empty second slot names only the '
          'kinds the first is not', (tester) async {
        await pump(tester, [(qty: 2, unit: unit)]);
        expect(find.byKey(const ValueKey('yield-2')), findsNothing);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('yield-2')), findsOneWidget);
        expect(find.text(label), findsNothing);
      });
    }
  });

  group('every section in kRecipeHeaderSections renders under', () {
    for (final MapEntry(key: name, value: hostOf) in _hosts.entries) {
      testWidgets(name, (tester) async {
        filterForuiSemanticsAssertions();
        tallSurface(tester);
        final container = _container();
        final host = await hostOf(container);
        await tester.pumpWidget(_form(container, host));
        await tester.pumpAndSettle();

        for (final section in kRecipeHeaderSections) {
          expect(
            find.text(section.label),
            findsOneWidget,
            reason: '$name does not render ${section.label}',
          );
        }
        // The rows inside the sections that were missing at review before
        // this seam existed — not just the eyebrows.
        expect(find.text('Keeps in the fridge'), findsOneWidget);
        expect(find.text('Freezes'), findsOneWidget);
        expect(find.text('Cook'), findsOneWidget);
        expect(find.text('Total'), findsOneWidget);
        // 0028 E9: FILE UNDER is one line stating where the recipe lives —
        // the recipe page's own eyebrow — not two selects to answer.
        expect(find.text('OUR COOKBOOK · UNSECTIONED'), findsOneWidget);
        expect(find.text('change'), findsOneWidget);
      });
    }
  });

  group('FILE UNDER is a fact you can change, on', () {
    for (final MapEntry(key: name, value: hostOf) in _hosts.entries) {
      testWidgets(name, (tester) async {
        filterForuiSemanticsAssertions();
        tallSurface(tester);
        final container = _container();
        final host = await hostOf(container);
        await tester.pumpWidget(_form(container, host));
        await tester.pumpAndSettle();

        // The line opens the picker rather than being one: the two selects
        // are absent until asked for.
        expect(find.text('Weeknights'), findsNothing);

        await tester.tap(find.text('OUR COOKBOOK · UNSECTIONED'));
        await tester.pumpAndSettle();
        expect(find.text('File under'), findsOneWidget);

        // And it still writes — the reason E9 demoted the control instead of
        // deleting it: this same form renders for every existing recipe, and
        // two creation doors have no shelf to inherit.
        await tester.tap(find.text('Our Cookbook').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Weeknights').last);
        await tester.pumpAndSettle();
        expect(host.header.bookId, 'b2');
      });
    }
  });

  group('every setter round-trips into the Recipe the host exposes, on', () {
    for (final MapEntry(key: name, value: hostOf) in _hosts.entries) {
      test(name, () async {
        final container = _container();
        final host = await hostOf(container);

        host
          ..setTitle('Weeknight Chicken Curry')
          ..setServings(6)
          ..setYields([(qty: 250, unit: g), (qty: 16, unit: tbsp)])
          ..setMeasures(const [
            RecipeMeasure(
              id: 'm-blob',
              recipeId: 'elsewhere',
              label: 'blob',
              amount: 15,
              unit: g,
            ),
          ])
          ..setCookTime(35 * 60)
          ..setTotalTime(70 * 60)
          ..setKeepsForDays(4)
          ..setFreezable(true)
          ..setFreezerDays(30)
          ..setBook('b2')
          ..setSection('s1');

        final h = host.header;
        expect(h.title, 'Weeknight Chicken Curry');
        expect(h.servingsBase, 6);
        expect(h.yields, [(qty: 250.0, unit: g), (qty: 16.0, unit: tbsp)]);
        expect(h.cookTimeSeconds, 2100);
        expect(h.totalTimeSeconds, 4200);
        expect(h.keepsForDays, 4);
        expect(h.freezable, isTrue);
        expect(h.freezerDays, 30);
        expect(h.bookId, 'b2');
        expect(h.sectionId, 's1');
        // A word lands in the draft this host holds, stamped with the recipe it
        // is now a word for — both hosts defer, and both land it with their own
        // Save (ADR-0011).
        expect(h.measures.single.label, 'blob');
        expect(h.measures.single.recipeId, h.id);

        // The shared rules hold on this host too: a book move clears the
        // section, and un-freezing drops the freezer window.
        host
          ..setBook('b1')
          ..setFreezable(false);
        expect(host.header.sectionId, isNull);
        expect(host.header.freezerDays, isNull);
      });
    }
  });

  group('the title is tidied when the field is left, on both hosts —', () {
    for (final MapEntry(key: name, value: hostOf) in _hosts.entries) {
      testWidgets(name, (tester) async {
        filterForuiSemanticsAssertions();
        tallSurface(tester);
        final container = _container();
        final host = await hostOf(container);
        await tester.pumpWidget(_form(container, host));
        await tester.pumpAndSettle();

        final title = find.descendant(
          of: find.byKey(const ValueKey('recipe-title')),
          matching: find.byType(TextField),
        );
        await tester.enterText(title, '  smoky   bean stew ');
        await tester.pump();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        // A title is a label on a shelf like any other name: it is Title
        // Cased, and no word ever changes, so there is nothing to tell.
        expect(host.header.title, 'Smoky Bean Stew');
        expect(
          tester.widget<TextField>(title).controller!.text,
          'Smoky Bean Stew',
        );
        expect(find.text('keep the old word'), findsNothing);
      });
    }
  });
}
