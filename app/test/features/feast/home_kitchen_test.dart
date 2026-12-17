/// The home's kitchen (plan 0071): an oven card each and the hob rings, every
/// count a `−`/`+` row. On its own page under Account, where every tap saves,
/// and in the first-feast sheet, which saves on Save.
library;

import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_run.dart'
    show FeastPlanningHint;
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_kitchen_form.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/forui_semantics.dart';
import '../../helpers/pump_app.dart';

class _Kitchens implements HomeKitchenRepository {
  final set = <HomeKitchen>[];

  @override
  Future<void> setKitchen(HomeKitchen kitchen) async => set.add(kitchen);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A phone's width with room for the whole page.
void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.reset);
}

List<Override> _home(
  HomeKitchen? kitchen,
  _Kitchens repo, {
  FeastPlanningHint? planning,
}) => [
  feastPlanningAnywhereProvider.overrideWith((ref) => Stream.value(planning)),
  homeKitchenProvider.overrideWith((ref) => Stream.value(kitchen)),
  homeNameProvider.overrideWith((ref) => Stream.value('Lisbon')),
  homeKitchenRepositoryProvider.overrideWithValue(repo),
];

/// The [icon] button on the row keyed [row].
Finder _step(String row, IconData icon) =>
    find.descendant(of: find.byKey(ValueKey(row)), matching: find.byIcon(icon));

Future<_Kitchens> _page(WidgetTester tester, HomeKitchen? kitchen) async {
  _tall(tester);
  final repo = _Kitchens();
  await tester.pumpAnsiApp(
    const HomeKitchenView(),
    overrides: _home(kitchen, repo),
  );
  await tester.pumpAndSettle();
  return repo;
}

const _two = HomeKitchen(
  ovens: [HomeOven(shelves: 3, sheets: 2), HomeOven()],
  small: 1,
  medium: 2,
  large: 2,
);

void main() {
  group('the page', () {
    testWidgets('while a feast is planned with it, the kitchen waits, and '
        'says which feast', (tester) async {
      _tall(tester);
      final repo = _Kitchens();
      await tester.pumpAnsiApp(
        const HomeKitchenView(),
        overrides: _home(
          _two,
          repo,
          planning: const FeastPlanningHint(
            feastId: 'f-1',
            name: 'Christmas dinner',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Christmas dinner is being planned with this kitchen. Change it '
          'once planning has finished.',
        ),
        findsOneWidget,
      );
      expect(find.text('Open planning'), findsOneWidget);
      await tester.tap(
        _step('kitchen-shelves-0', FLucideIcons.plus),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(repo.set, isEmpty);
    });

    testWidgets('not set, it opens on the first guess and the first tap '
        'saves the lot', (tester) async {
      final repo = await _page(tester, null);

      expect(find.textContaining('not set yet'), findsOneWidget);
      expect(find.text('Oven 1'), findsOneWidget);
      expect(find.text('Oven 2'), findsNothing);
      expect(find.text('2 shelves · 1 sheet each'), findsOneWidget);

      await tester.tap(_step('kitchen-shelves-0', FLucideIcons.plus));
      await tester.pumpAndSettle();
      expect(repo.set.single.ovens.single.shelves, 3);
      expect(repo.set.single.medium, 4, reason: 'the guess came with it');
    });

    testWidgets('an oven card each, with its own counts', (tester) async {
      final repo = await _page(tester, _two);

      expect(find.textContaining('for planning a feast here'), findsOneWidget);
      expect(find.text('Oven 1'), findsOneWidget);
      expect(find.text('3 shelves · 2 sheets each'), findsOneWidget);
      expect(find.text('Oven 2'), findsOneWidget);
      expect(find.text('Shelves'), findsNWidgets(2));
      expect(find.text('HOB RINGS'), findsOneWidget);

      await tester.tap(_step('kitchen-sheets-1', FLucideIcons.plus));
      await tester.pumpAndSettle();
      expect(repo.set.single.ovens.last.sheets, 2);
      expect(repo.set.single.ovens.first, _two.ovens.first);
    });

    testWidgets('Add an oven copies the last; Remove takes that one', (
      tester,
    ) async {
      filterForuiSemanticsAssertions();
      final repo = await _page(tester, _two);

      await tester.tap(find.byKey(const ValueKey('kitchen-add-oven')));
      await tester.pumpAndSettle();
      expect(repo.set.last.ovens, [..._two.ovens, _two.ovens.last]);

      await tester.tap(find.byKey(const ValueKey('kitchen-oven-0-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove this oven'));
      await tester.pumpAndSettle();
      expect(repo.set.last.ovens, [_two.ovens.last]);
    });

    testWidgets('one oven has nothing to remove', (tester) async {
      await _page(tester, const HomeKitchen());
      expect(find.byKey(const ValueKey('kitchen-oven-0-more')), findsNothing);
    });

    testWidgets('four ovens have nothing to add', (tester) async {
      await _page(tester, const HomeKitchen().withOvens(kMaxOvens));
      expect(find.byKey(const ValueKey('kitchen-add-oven')), findsNothing);
    });

    testWidgets('no rings is the floor', (tester) async {
      final repo = await _page(tester, const HomeKitchen());

      await tester.tap(_step('kitchen-small', FLucideIcons.minus));
      await tester.pumpAndSettle();
      expect(repo.set, isEmpty);
    });
  });

  group('the row', () {
    Future<void> row(WidgetTester tester, HomeKitchen? kitchen) async {
      await tester.pumpAnsiApp(
        FItemGroup(children: const [HomeKitchenRow()]),
        overrides: _home(kitchen, _Kitchens()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('says what the kitchen holds', (tester) async {
      await row(tester, _two);
      expect(find.text('2 ovens, 5 shelves, 5 rings'), findsOneWidget);
    });

    testWidgets('or that it is not set yet', (tester) async {
      await row(tester, null);
      expect(find.text('not set yet'), findsOneWidget);
    });
  });

  group('the first-feast sheet', () {
    testWidgets('the same oven cards; Save hands back what was set', (
      tester,
    ) async {
      _tall(tester);
      final repo = _Kitchens();
      HomeKitchen? saved;
      await tester.pumpAnsiApp(
        SingleChildScrollView(
          child: FirstKitchenSheet(onLater: () {}, onSave: (k) => saved = k),
        ),
        overrides: _home(null, repo),
      );
      await tester.pumpAndSettle();

      expect(find.text('What’s in your kitchen?'), findsOneWidget);
      expect(find.text('Oven 1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('kitchen-add-oven')));
      await tester.pumpAndSettle();
      expect(repo.set, isEmpty, reason: 'the sheet saves on Save');

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved?.ovens, hasLength(2));
    });
  });
}
