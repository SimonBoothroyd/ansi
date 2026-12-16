import 'dart:async';

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/core/theme/ansi_tokens.dart';
import 'package:ansi/core/units/macros.dart';
import 'package:ansi/core/units/measure.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/cook_plan/data/cook_plan_providers.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan.dart';
import 'package:ansi/features/cook_plan/domain/cook_plan_repository.dart';
import 'package:ansi/features/cook_plan/domain/leftovers.dart';
import 'package:ansi/features/ingredients/data/ingredient_providers.dart';
import 'package:ansi/features/planning/data/planning_providers.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/domain/planning_repository.dart';
import 'package:ansi/features/planning/presentation/meal_fields.dart';
import 'package:ansi/features/planning/presentation/week_format.dart';
import 'package:ansi/features/planning/presentation/week_header.dart';
import 'package:ansi/features/planning/presentation/week_macro_widgets.dart';
import 'package:ansi/features/planning/presentation/week_view.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/planning/presentation/week_widgets.dart';
import 'package:ansi/features/recipes/data/recipe_providers.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:ansi/features/recipes/domain/recipe_macros.dart';
import 'package:ansi/features/recipes/domain/recipe_repository.dart';
import 'package:ansi/features/recipes/presentation/recipe_view.dart';
import 'package:ansi/features/recipes/presentation/recipe_view_models.dart'
    show servingsFromQuery;
import 'package:ansi/shared/tour_anchor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/fake_cook_plan_repository.dart';
import '../../helpers/fake_ingredient_repository.dart';
import '../../helpers/fake_leftover_repository.dart';
import '../../helpers/fake_measure_repository.dart';
import '../../helpers/fake_planning_repository.dart';
import '../../helpers/fake_recipe_repository.dart';
import '../../helpers/fake_week_variant_repository.dart';
import '../../helpers/fonts.dart';
import '../../helpers/forui_semantics.dart';
import '../../helpers/macro_line.dart';
import '../../helpers/pump_app.dart';

/// A canned planner: emits [week] for the current week and [last] as the
/// reference week, with two members. Mutations are inert.
class _FakePlanningRepo extends FakePlanningRepository {
  _FakePlanningRepo({
    this.week,
    this.last,
    this.onCopy,
    List<Member> roster = const [
      Member(id: 'm1', displayName: 'Ada'),
      Member(id: 'm2', displayName: 'Jun'),
    ],
  }) : super(roster);

  final WeekPlan? week;
  final WeekPlan? last;
  final void Function(DateTime weekStart)? onCopy;

  @override
  Stream<WeekPlan?> watchWeek(DateTime weekStart) => Stream.value(week);

  @override
  Future<WeekPlan?> mostRecentWeekBefore(DateTime weekStart) async => last;

  @override
  Future<CopyLastWeekResult> copyLastWeek(DateTime weekStart) async {
    onCopy?.call(weekStart);
    return (meals: 0, variantsLeftBehind: const <VariantLeftBehind>[]);
  }
}

/// A planner whose recipe add lands only when [landed] completes: a write
/// still in flight when the Add button is tapped again.
class _SlowAddPlanningRepo extends _FakePlanningRepo {
  _SlowAddPlanningRepo(WeekPlan week, this.landed) : super(week: week);

  final Future<void> landed;

  @override
  Future<String> addEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String recipeId,
    required List<String> eaterIds,
    int? portions,
    String? cooking,
  }) async {
    final id = await super.addEntry(
      weekStart: weekStart,
      dayOfWeek: dayOfWeek,
      mealSlot: mealSlot,
      recipeId: recipeId,
      eaterIds: eaterIds,
      portions: portions,
      cooking: cooking,
    );
    await landed;
    return id;
  }
}

/// A planner whose writes are REAL to the stream: `removeEntry` re-emits the
/// week without the entry, `restoreEntry` brings the same row back and
/// `addEntry` re-emits it with a new one, which is what lets a test watch the
/// `−` and its undo round-trip (E3).
class _LivePlanningRepo extends _FakePlanningRepo {
  _LivePlanningRepo(WeekPlan week) : _week = week, super(week: week);

  WeekPlan _week;
  final _ctrl = StreamController<WeekPlan?>.broadcast();
  final _removed = <String, PlanEntry>{};

  @override
  Stream<WeekPlan?> watchWeek(DateTime weekStart) async* {
    yield _week;
    yield* _ctrl.stream;
  }

  @override
  Future<void> removeEntry(String entryId) async {
    for (final e in _week.entries) {
      if (e.id == entryId) _removed[entryId] = e;
    }
    _week = _week.copyWith(
      entries: [..._week.entries.where((e) => e.id != entryId)],
    );
    _ctrl.add(_week);
  }

  @override
  Future<void> restoreEntry(String entryId) async {
    await super.restoreEntry(entryId);
    final back = _removed.remove(entryId);
    if (back == null) return;
    _week = _week.copyWith(entries: [..._week.entries, back]);
    _ctrl.add(_week);
  }

  @override
  Future<void> setMealSlot(String entryId, String mealSlot) async {
    await super.setMealSlot(entryId, mealSlot);
    _week = _week.copyWith(
      entries: [
        for (final e in _week.entries)
          if (e.id == entryId) e.copyWith(mealSlot: mealSlot) else e,
      ],
    );
    _ctrl.add(_week);
  }

  @override
  Future<String> addEntry({
    required DateTime weekStart,
    required int dayOfWeek,
    required String mealSlot,
    required String recipeId,
    required List<String> eaterIds,
    int? portions,
    String? cooking,
  }) async {
    // A NEW id, as the real repository gives: the undo puts the meal back, it
    // does not resurrect the row.
    final id = 'e${_week.entries.length + 1}-undone';
    _week = _week.copyWith(
      entries: [
        ..._week.entries,
        PlanEntry(
          id: id,
          dayOfWeek: dayOfWeek,
          mealSlot: mealSlot,
          recipeId: recipeId,
          recipeTitle: 'Weeknight Chicken Curry',
          eaterIds: eaterIds,
          portions: portions,
        ),
      ],
    );
    _ctrl.add(_week);
    return id;
  }
}

/// A library of one recipe, with whatever macro summary the test needs — the
/// week reads `RecipeSummary.macros`, the same figure the picker rows show.
FakeRecipeRepository _recipesRepo(RecipeMacroSummary? macros) =>
    FakeRecipeRepository(
      summaries: [
        RecipeSummary(
          id: 'r1',
          title: 'Weeknight Chicken Curry',
          servingsBase: 2,
          macros: macros,
        ),
      ],
    );

/// Every host wires a cook-plan repo, because the Week reads its markers back
/// off the plan (D6) — no test should reach for a real database to draw a row.
List<Override> _withCook(List<Override> extra, CookPlanRepository? cook) => [
  cookPlanRepositoryProvider.overrideWithValue(
    cook ?? FakeCookPlanRepository(),
  ),
  // Since step 8.14 the add door searches the VOCABULARY as well as the
  // recipes (C-D1), so every host here answers for it — with nothing, which
  // is the honest answer for a suite about dishes.
  ingredientRepositoryProvider.overrideWithValue(
    const ReadOnlyIngredientRepo(),
  ),
  // Planning an ingredient opens the quantity sheet, which draws the row's
  // measure chips off this repository. Every host answers for it, with no
  // measures — the sheet then opens on the row's own default unit.
  measureRepositoryProvider.overrideWithValue(FakeMeasureRepo()),
  // No recipe is varied for this week unless a test says so — the week then
  // reads exactly the Library's per-recipe figures.
  weekVariantRepositoryProvider.overrideWithValue(FakeWeekVariantRepository()),
  ...extra,
];

Widget _host(List<Override> overrides, {CookPlanRepository? cook}) =>
    ProviderScope(
      overrides: _withCook(overrides, cook),
      child: MaterialApp(
        home: FTheme(data: ansiThemeData(), child: const WeekView()),
      ),
    );

/// The same view inside a real router, so a tap's destination is observable.
/// `expose` hands the router back for the test to read the location from.
Widget _routedHost(List<Override> overrides, void Function(GoRouter) expose) =>
    routedHost(
      initial: '/week',
      overrides: _withCook(overrides, null),
      expose: expose,
      routes: {
        '/week': (_, state) => WeekView(
          weekKey: state.uri.queryParameters['week'],
          dayKey: state.uri.queryParameters['day'],
        ),
        '/recipes/:id': (_, state) =>
            FScaffold(child: Text('recipe ${state.pathParameters['id']}')),
      },
    );

/// Pumps the Week over a planner and a recipe library, then settles.
///
/// Every test in this file wires the same two repositories and the same
/// cook-plan fake; what varies is the week the planner holds, so that is the
/// only argument most of them pass. [expose] switches to the routed host and
/// hands the router back, for the tests that follow a tap somewhere else.
Future<void> _pumpWeek(
  WidgetTester tester, {
  PlanningRepository? planning,
  RecipeRepository? recipes,
  CookPlanRepository? cook,
  WeekShape shape = WeekShape.monday,
  void Function(GoRouter)? expose,
  List<Override> extra = const [],
}) async {
  final overrides = [
    planningRepositoryProvider.overrideWithValue(
      planning ?? _FakePlanningRepo(),
    ),
    recipeRepositoryProvider.overrideWithValue(
      recipes ?? FakeRecipeRepository(),
    ),
    weekShapeProvider.overrideWithValue(shape),
    ...extra,
  ];
  await tester.pumpWidget(
    expose == null
        ? _host(overrides, cook: cook)
        : _routedHost(overrides, expose),
  );
  await tester.pumpAndSettle();
}

WeekPlan _plannedWeek({int? portions, List<String> eaters = const ['m1']}) =>
    WeekPlan(
      id: 'w',
      weekStart: DateTime.utc(2026, 8, 24),
      entries: [
        PlanEntry(
          id: 'e1',
          dayOfWeek: 3,
          mealSlot: 'Dinner',
          recipeId: 'r1',
          recipeTitle: 'Weeknight Chicken Curry',
          eaterIds: eaters,
          portions: portions,
        ),
      ],
    );

/// A week holding one SNACK — a bare ingredient, not a dish (step 8.14). Its
/// vocab numbers ride on the entry, as the repository loads them.
WeekPlan _snackWeek({
  List<String> eaters = const ['m1'],
  double? quantity = 1,
  Unit? unit = pieces,
  Measure? measure = const Measure(id: 'mz', label: 'bar', amount: 60),
  Macros? macros = const Macros(kcal: 350, protein: 33, carb: 30, fat: 11),
}) => WeekPlan(
  id: 'w',
  weekStart: DateTime.utc(2026, 8, 24),
  entries: [
    PlanEntry(
      id: 'e1',
      dayOfWeek: 3,
      mealSlot: 'Snack',
      ingredientId: 'i1',
      ingredientName: 'Protein bar',
      quantity: quantity,
      unit: unit,
      measureId: measure?.id,
      measure: measure,
      nutrition: (
        macros: macros,
        basis: MacrosBasis.perG,
        densityGPerMl: null,
        pieceBasisAmount: null,
      ),
      eaterIds: eaters,
    ),
  ],
);

/// One macro slot of the confirm sheet's fold, typed into. The key is on the
/// field, so the [EditableText] under it is what takes the text.
Future<void> _typeMacro(WidgetTester tester, String label, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(ValueKey('macro-$label')),
      matching: find.byType(EditableText),
    ),
    text,
  );
  await tester.pumpAndSettle();
}

/// Taps the sheet's Add button, scrolling it into view first: the sheet is a
/// scrolling column, and on a small surface the button sits under the fold.
Future<void> _addFromTheSheet(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Add to Thursday'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Add to Thursday'));
  await tester.pumpAndSettle();
}

/// A week holding one meal eaten OUT — the words, and the figures when they
/// were stated.
WeekPlan _outWeek({
  List<String> eaters = const ['m1'],
  Macros? macros = const Macros(kcal: 620, protein: 42, carb: 55, fat: 24),
  String label = 'Office lunch',
}) => WeekPlan(
  id: 'w',
  weekStart: DateTime.utc(2026, 8, 24),
  entries: [
    PlanEntry(
      id: 'e1',
      dayOfWeek: 3,
      mealSlot: 'Lunch',
      label: label,
      macros: macros,
      eaterIds: eaters,
    ),
  ],
);

/// A planner whose removal of a meal eaten out is real to the stream, so the
/// row can be watched leaving and its undo watched writing.
class _LiveOutRepo extends _FakePlanningRepo {
  _LiveOutRepo(WeekPlan week) : _week = week, super(week: week);

  WeekPlan _week;
  final _ctrl = StreamController<WeekPlan?>.broadcast();

  @override
  Stream<WeekPlan?> watchWeek(DateTime weekStart) async* {
    yield _week;
    yield* _ctrl.stream;
  }

  final _removed = <String, PlanEntry>{};

  @override
  Future<void> removeEntry(String entryId) async {
    for (final e in _week.entries) {
      if (e.id == entryId) _removed[entryId] = e;
    }
    _week = _week.copyWith(
      entries: [..._week.entries.where((e) => e.id != entryId)],
    );
    _ctrl.add(_week);
  }

  @override
  Future<void> restoreEntry(String entryId) async {
    await super.restoreEntry(entryId);
    final back = _removed.remove(entryId);
    if (back == null) return;
    _week = _week.copyWith(entries: [..._week.entries, back]);
    _ctrl.add(_week);
  }
}

/// Ada eats a portion, Jun three-quarters of one (plan 0027).
const _factoredRoster = [
  Member(id: 'm1', displayName: 'Ada'),
  Member(id: 'm2', displayName: 'Jun', portionFactor: 0.75),
];

/// The same recipe twice, inside one fridge window — the shape that gives a
/// dish row something to say on its second line.
WeekPlan _batchedWeek() => WeekPlan(
  id: 'w',
  weekStart: DateTime.utc(2026, 8, 24),
  entries: const [
    PlanEntry(
      id: 'e1',
      dayOfWeek: 0,
      mealSlot: 'Dinner',
      recipeId: 'r1',
      recipeTitle: 'Weeknight Chicken Curry',
      eaterIds: ['m1', 'm2'],
    ),
    PlanEntry(
      id: 'e2',
      dayOfWeek: 2,
      mealSlot: 'Dinner',
      recipeId: 'r1',
      recipeTitle: 'Weeknight Chicken Curry',
      eaterIds: ['m1', 'm2'],
    ),
  ],
);

void main() {
  group('the week switcher', () {
    final monday = WeekShape.monday.weekStartOf(DateTime.now());
    String titleFor(int weeksAhead) {
      final t = formatWeekTitle(
        monday.add(Duration(days: 7 * weeksAhead)),
        monday,
        WeekShape.monday,
      );
      return t.date == null ? t.label : '${t.label} · ${t.date}';
    }

    testWidgets('names this week, and the chevrons step off it', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
      );

      expect(find.text(titleFor(0)), findsOneWidget);
      // No banner and no return pill while the current week is on screen.
      expect(find.text('this week'), findsNothing);

      await tester.tap(find.byIcon(FLucideIcons.chevronRight).first);
      await tester.pumpAndSettle();
      expect(find.text(titleFor(1)), findsOneWidget);

      await tester.tap(find.byIcon(FLucideIcons.chevronLeft).first);
      await tester.tap(find.byIcon(FLucideIcons.chevronLeft).first);
      await tester.pumpAndSettle();
      expect(find.text(titleFor(-1)), findsOneWidget);
    });

    testWidgets('another week shows no banner and no pill — the switcher in '
        'every header is the signal, and its menu is the way '
        'home', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
      );

      // The menu speaks in this tab's derivation for the week on screen.
      await tester.tap(find.text(titleFor(0)));
      await tester.pumpAndSettle();
      expect(find.text('1 meal'), findsOneWidget);
      await tester.tap(find.text('Next week'));
      await tester.pumpAndSettle();
      expect(find.text(titleFor(1)), findsOneWidget);

      // Retired, not reworded: Cook and Shop carry the same switcher now.
      expect(find.textContaining('Cook and Shop follow it too'), findsNothing);
      expect(find.text('this week'), findsNothing);

      await tester.tap(find.text(titleFor(1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This week'));
      await tester.pumpAndSettle();
      expect(find.text(titleFor(0)), findsOneWidget);
    });

    testWidgets('the title menu jumps weeks and owns "copy last week"', (
      tester,
    ) async {
      final copied = <DateTime>[];
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _plannedWeek(),
          last: _plannedWeek(),
          onCopy: copied.add,
        ),
      );

      await tester.tap(find.text(titleFor(0)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last week'));
      await tester.pumpAndSettle();
      expect(find.text(titleFor(-1)), findsOneWidget);

      await tester.tap(find.text(titleFor(-1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy last week into this one'));
      await tester.pumpAndSettle();
      // It copies into the week you are STANDING on, not into today's.
      expect(copied, [monday.subtract(const Duration(days: 7))]);

      await tester.tap(find.text(titleFor(-1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This week'));
      await tester.pumpAndSettle();
      expect(find.text(titleFor(0)), findsOneWidget);
    });
  });

  group('the empty week is a state of this screen, not a page', () {
    final last = WeekPlan(
      id: 'w0',
      weekStart: DateTime.utc(2026, 8, 17),
      entries: const [
        PlanEntry(
          id: 'e0',
          dayOfWeek: 0,
          mealSlot: 'Dinner',
          recipeId: 'r1',
          recipeTitle: 'Ragu',
          eaterIds: ['m1'],
        ),
      ],
    );

    testWidgets('everything a full week has still renders, with nothing in '
        'it', (tester) async {
      await _pumpWeek(tester, planning: _FakePlanningRepo());

      // The blank-week PAGE is gone, and with it the widget doing a
      // navigation's job.
      expect(find.text('A blank week'), findsNothing);
      expect(find.text('Last week, for reference'), findsNothing);

      // The chrome the old page hid — above all the switcher, the one control
      // that gets you OUT of an empty week.
      expect(find.byType(WeekSwitcher), findsOneWidget);
      // E1: no `Edit` — the mode is gone, so there is no chrome for it.
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Everyone'), findsOneWidget);

      // Seven day cards, each with its own quiet add door, plus the one
      // primary at the top.
      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('nothing planned'), findsWidgets);
      expect(find.text('Add the first meal'), findsOneWidget);

      // With no earlier week, the copy affordance is absent.
      expect(find.text('copy last week'), findsNothing);
    });

    testWidgets('the week band says so rather than adding up to zero', (
      tester,
    ) async {
      await _pumpWeek(tester, planning: _FakePlanningRepo());
      await tester.dragUntilVisible(
        find.text('no meals yet'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();

      expect(find.text('no meals yet'), findsOneWidget);
      expect(macroTextContaining('kcal'), findsNothing);
    });

    testWidgets('"copy last week" is offered inline ONLY while the week is '
        'empty', (tester) async {
      await _pumpWeek(tester, planning: _FakePlanningRepo(last: last));
      expect(find.text('copy last week'), findsOneWidget);

      // The same week with a meal on it: the chip is gone, and the switcher
      // menu is its permanent home.
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek(), last: last),
      );
      expect(find.text('copy last week'), findsNothing);
      expect(find.text('Add the first meal'), findsNothing);
    });

    testWidgets('removing the last meal does NOT change what screen you are '
        'on', (tester) async {
      // The old branch fired on entries.isEmpty too, so one removal teleported
      // you off the grid mid-edit. Now the day card is still there and simply
      // shows its quiet line.
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
      );
      expect(find.text('Thursday'), findsOneWidget);

      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: WeekPlan(id: 'w', weekStart: DateTime.utc(2026, 8, 24)),
        ),
      );
      expect(find.text('Thursday'), findsOneWidget);
      expect(find.text('nothing planned'), findsWidgets);
    });
  });

  group('honest macros', () {
    const complete = RecipeMacroSummary(
      perServing: Macros(kcal: 500, protein: 30, carb: 40, fat: 20),
    );
    const incomplete = RecipeMacroSummary(stubLines: 1);

    testWidgets('a resolved day shows its cells AND its denominator', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
        recipes: _recipesRepo(complete),
      );

      // One eater × 500 kcal/serving, in the dense line's grammar.
      expect(macroText('500 kcal · 30P 40C 20F'), findsWidgets);
      // The denominator is mandatory — a bare number is never drawn.
      expect(find.text('1 meal'), findsWidgets);
      // A day with nothing on it shows its quiet add door instead of a macro
      // line — and NEVER a zero.
      expect(find.text('nothing planned'), findsWidgets);
      expect(macroText('0 kcal · 0P 0C 0F'), findsNothing);
    });

    testWidgets('a day whose only meal is incomplete draws NO number', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
        recipes: _recipesRepo(incomplete),
      );

      // The badge and the reason, in incompleteNote's exact words.
      expect(find.text('incomplete'), findsWidgets);
      expect(
        find.textContaining('Weeknight Chicken Curry \u00b7 1 stub line'),
        findsWidgets,
      );
      // …and not one kcal figure anywhere on the screen (the week is that one
      // meal, so the band refuses too).
      expect(macroTextContaining('kcal'), findsNothing);
    });

    testWidgets('the week band is labelled PLANNED and refuses a target '
        'reading', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
        recipes: _recipesRepo(complete),
      );
      await tester.dragUntilVisible(
        find.text('PLANNED \u00b7 WEEK \u00b7 EVERYONE'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 of 7 days'), findsOneWidget);
      expect(find.textContaining('kcal/day (1 day)'), findsOneWidget);
      expect(find.textContaining('not a daily target'), findsNothing);
    });

    testWidgets('an empty week says so rather than adding up to zero', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
        recipes: _recipesRepo(complete),
      );
      // The lens picks a member who eats nothing on this week.
      await tester.tap(find.text('Jun'));
      await tester.pumpAndSettle();
      expect(find.text('no meals for Jun'), findsWidgets);
      expect(macroTextContaining('kcal'), findsNothing);
    });

    testWidgets('the lens DIMS rather than removes', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
        recipes: _recipesRepo(complete),
      );

      expect(find.text('Everyone'), findsOneWidget); // was "Shared"
      await tester.tap(find.text('Jun'));
      await tester.pumpAndSettle();

      // Ada-and-Jun's meal is not Jun's… but it is STILL on screen, dimmed —
      // a day somebody else cooks for themselves is not an empty day.
      expect(find.text('Weeknight Chicken Curry'), findsOneWidget);
      final opacity = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.text('Weeknight Chicken Curry'),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, lessThan(1));
    });
  });

  testWidgets('the confirm sheet still opens when the Week is gone under the '
      'picker (the keyboard-shrinks-the-list case)', (tester) async {
    // The picker's search brings the keyboard, which shrinks the week's list:
    // the day card whose door opened the flow can be unmounted by the time a
    // recipe is tapped. The confirm sheet opens from a context that outlives
    // the card (`hostContextOf`) — a `context.mounted` bail used to drop the
    // pick here.
    filterForuiSemanticsAssertions();
    final show = ValueNotifier(true);
    addTearDown(show.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _withCook([
          planningRepositoryProvider.overrideWithValue(
            _FakePlanningRepo(week: _plannedWeek()),
          ),
          recipeRepositoryProvider.overrideWithValue(_recipesRepo(null)),
        ], null),
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, visible, _) =>
                visible ? const WeekView() : const SizedBox.shrink(),
          ),
          builder: (context, child) =>
              FTheme(data: ansiThemeData(), child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add a meal').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Search recipes and foods'),
      findsOneWidget,
      reason: 'the picker',
    );

    show.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(WeekView), findsNothing);

    await tester.tap(find.text('Weeknight Chicken Curry').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Add to plan'), findsOneWidget, reason: 'confirm sheet');
  });

  testWidgets('a long dish name wraps under itself, never on into the slot '
      'label beside its second line', (tester) async {
    // A phone's width, give or take the test font's wider letters.
    tester.view.physicalSize = const Size(440, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const title = 'Grandma’s Slow Sunday Hamburger Helper';
    await _pumpWeek(
      tester,
      planning: _FakePlanningRepo(
        week: WeekPlan(
          id: 'w',
          weekStart: DateTime.utc(2026, 8, 24),
          entries: const [
            PlanEntry(
              id: 'e1',
              dayOfWeek: 0,
              mealSlot: 'Breakfast',
              recipeId: 'r1',
              recipeTitle: title,
              eaterIds: ['m1'],
            ),
          ],
        ),
      ),
      recipes: _recipesRepo(null),
    );
    final name = tester.getRect(find.text(title));
    final label = tester.getRect(find.text('BREAKFAST'));
    // The name wraps: two lines at least.
    expect(name.height, greaterThan(30));
    // The label stands level with its first line, not its middle.
    expect(label.center.dy, lessThan(name.top + name.height / 2 - 4));
    expect(label.height, lessThan(16), reason: 'the label never wraps');
  });

  group('a dish with a pot to eat from', () {
    /// The morning of this week's Monday, so Thursday's meal is ahead.
    final monday = WeekShape.monday
        .weekStartOf(DateTime.now())
        .add(const Duration(hours: 9));
    final mondayDate = DateTime(monday.year, monday.month, monday.day);
    DateTime day(int offset) =>
        DateTime(monday.year, monday.month, monday.day + offset);

    /// Opens Thursday's confirm sheet for the curry, with [pot] the household
    /// can eat from.
    Future<_FakePlanningRepo> openConfirm(
      WidgetTester tester, {
      required Leftover pot,
      List<Leftover> more = const [],
    }) async {
      filterForuiSemanticsAssertions();
      final planning = _FakePlanningRepo(week: _plannedWeek());
      await _pumpWeek(
        tester,
        planning: planning,
        recipes: _recipesRepo(null),
        extra: [
          clockProvider.overrideWithValue(() => monday),
          leftoverRepositoryProvider.overrideWithValue(
            FakeLeftoverRepository([pot, ...more]),
          ),
        ],
      );
      await tester.tap(find.text('add a meal').first);
      await tester.pumpAndSettle();
      // The recipe's own row, below the Leftovers block.
      await tester.ensureVisible(find.text('Weeknight Chicken Curry').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weeknight Chicken Curry').last);
      await tester.pumpAndSettle();
      return planning;
    }

    Leftover frozen({double portions = 2}) => Leftover(
      id: 'f1',
      place: LeftoverPlace.freezer,
      recipeId: 'r1',
      title: 'Weeknight Chicken Curry',
      since: mondayDate.subtract(const Duration(days: 30)),
      goodUntil: null,
      box: portions,
    );

    Future<void> add(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Add to Thursday'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to Thursday'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks From leftovers or Cook fresh, picks neither, and From '
        'leftovers plans the meal from the pot', (tester) async {
      final planning = await openConfirm(tester, pot: frozen());
      expect(find.text('From leftovers'), findsOneWidget);
      expect(find.text('2 left'), findsOneWidget);
      expect(find.text('Cook fresh'), findsOneWidget);
      // Nothing is picked for the household, so Add waits.
      for (final choice in ['From leftovers', 'Cook fresh']) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(RegExp('^$choice'))),
          isNot(matchesSemantics(isSelected: true)),
        );
      }
      await add(tester);
      expect(planning.recipeEntries, isEmpty);

      await tester.tap(find.text('From leftovers'));
      await tester.pumpAndSettle();
      await add(tester);
      expect(planning.recipeEntries.single.cooking, 'f1');
    });

    testWidgets('Cook fresh plans a meal to cook', (tester) async {
      final planning = await openConfirm(tester, pot: frozen());
      await tester.tap(find.text('Cook fresh'));
      await tester.pumpAndSettle();
      await add(tester);
      expect(planning.recipeEntries.single.cooking, isNull);
    });

    testWidgets('no outcome shows before a pick: Cook fresh draws its batch '
        'strip, From leftovers what it leaves', (tester) async {
      await openConfirm(tester, pot: frozen(portions: 3));
      expect(find.byType(MealBatchStrip), findsNothing);
      expect(find.textContaining('after this'), findsNothing);
      await tester.tap(find.text('Cook fresh'));
      await tester.pumpAndSettle();
      expect(find.byType(MealBatchStrip), findsOneWidget);
      await tester.tap(find.text('From leftovers'));
      await tester.pumpAndSettle();
      expect(find.byType(MealBatchStrip), findsNothing);
      expect(find.textContaining('still left after this'), findsOneWidget);
    });

    testWidgets('two pots: the choice names the one it links to by its '
        'cooked day, and the meal may take the dish as a whole', (
      tester,
    ) async {
      final fridge = Leftover(
        id: 'c1',
        place: LeftoverPlace.fridge,
        recipeId: 'r1',
        title: 'Weeknight Chicken Curry',
        since: mondayDate,
        goodUntil: day(4),
        box: 1,
      );
      final planning = await openConfirm(
        tester,
        pot: fridge,
        more: [frozen(portions: 1)],
      );
      expect(find.text('1 left · cooked today'), findsOneWidget);

      await tester.tap(find.text('From leftovers'));
      await tester.pumpAndSettle();
      // One in the fridge and one in the freezer: two portions are there.
      expect(find.textContaining('only'), findsNothing);
      await add(tester);
      expect(planning.recipeEntries.single.cooking, 'c1');
    });

    testWidgets('From leftovers cannot take more than is left', (tester) async {
      final planning = await openConfirm(tester, pot: frozen(portions: 1));
      // Ada and Jun both eat: two portions from one.
      await tester.tap(find.text('From leftovers'));
      await tester.pumpAndSettle();
      await add(tester);
      expect(find.text('only 1 portion left'), findsOneWidget);
      expect(planning.recipeEntries, isEmpty);
    });

    testWidgets('a fridge pot asks too', (tester) async {
      await openConfirm(
        tester,
        pot: Leftover(
          id: 'c1',
          place: LeftoverPlace.fridge,
          recipeId: 'r1',
          title: 'Weeknight Chicken Curry',
          since: mondayDate,
          goodUntil: day(4),
          box: 3,
        ),
      );
      expect(find.text('From leftovers'), findsOneWidget);
      expect(find.text('3 left'), findsOneWidget);
    });

    testWidgets('a pot not cooked yet says when it cooks, and From leftovers '
        'adds the meal to it, whatever it has free', (tester) async {
      final planning = await openConfirm(
        tester,
        pot: Leftover(
          id: 'u1',
          place: LeftoverPlace.fridge,
          recipeId: 'r1',
          title: 'Weeknight Chicken Curry',
          since: day(1),
          goodUntil: day(4),
          box: 2,
          planned: 2,
          cooked: false,
        ),
      );
      expect(find.text('cooks Tue'), findsOneWidget);
      await tester.tap(find.text('From leftovers'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(RegExp('after this|uses all|portions? left')),
        findsNothing,
      );
      await add(tester);
      expect(planning.recipeEntries.single.cooking, 'u1');
    });
  });

  group('the confirm sheet asks only the slot', () {
    /// Drives the add flow from Thursday — the day [week] plans (by default
    /// `_plannedWeek`), and so the only card whose add line reads `add a
    /// meal` — to the confirm sheet.
    Future<void> openConfirm(WidgetTester tester, {WeekPlan? week}) async {
      filterForuiSemanticsAssertions();
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: week ?? _plannedWeek()),
        recipes: _recipesRepo(null),
      );
      await tester.tap(find.text('add a meal').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weeknight Chicken Curry').last);
      await tester.pumpAndSettle();
    }

    testWidgets('the day it was opened from is stated, never asked', (
      tester,
    ) async {
      await openConfirm(tester);
      expect(find.text('Add to plan'), findsOneWidget);
      // The day arrived with the flow: subtitle above, button below.
      expect(find.text('to · Thursday'), findsOneWidget);
      expect(find.text('Add to Thursday'), findsOneWidget);
      // And no day control: the 49-item `Day · Slot` menu is gone, with every
      // `<day> · <slot>` pair it used to offer.
      expect(find.textContaining('Thursday · '), findsNothing);
      expect(find.textContaining('Monday · '), findsNothing);
      expect(find.byType(MealSlotPicker), findsOneWidget);
    });

    testWidgets("stepping the portions back to the eaters' own clears the "
        'override', (tester) async {
      filterForuiSemanticsAssertions();
      final planning = _FakePlanningRepo(week: _plannedWeek());
      await _pumpWeek(tester, planning: planning, recipes: _recipesRepo(null));
      await tester.tap(find.text('add a meal').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weeknight Chicken Curry').last);
      await tester.pumpAndSettle();

      final stepper = find.byType(MealPortionsStepper);
      await tester.ensureVisible(stepper);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: stepper, matching: find.byIcon(FLucideIcons.plus)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('overrides the eaters'), findsOneWidget);
      await tester.tap(
        find.descendant(of: stepper, matching: find.byIcon(FLucideIcons.minus)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('overrides the eaters'), findsNothing);

      await tester.ensureVisible(find.text('Add to Thursday'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to Thursday'));
      await tester.pumpAndSettle();
      expect(planning.recipeEntries.single.portions, isNull);
    });

    testWidgets('a double-tapped Add writes once and closes only the sheet', (
      tester,
    ) async {
      filterForuiSemanticsAssertions();
      final landed = Completer<void>();
      final planning = _SlowAddPlanningRepo(_plannedWeek(), landed.future);
      await _pumpWeek(
        tester,
        planning: planning,
        recipes: _recipesRepo(null),
        expose: (_) {},
      );
      await tester.tap(find.text('add a meal').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weeknight Chicken Curry').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add to Thursday'));
      await tester.pumpAndSettle();
      // Two taps while the first write is still in flight.
      await tester.tap(find.text('Add to Thursday'));
      await tester.pump();
      await tester.tap(find.text('Add to Thursday'), warnIfMissed: false);
      await tester.pump();
      landed.complete();
      await tester.pumpAndSettle();

      expect(planning.recipeEntries, hasLength(1));
      expect(find.text('Add to plan'), findsNothing, reason: 'sheet closed');
      expect(find.byType(WeekView), findsOneWidget, reason: 'page kept');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a meal beside a pot not cooked yet shows the batch it '
        'joins', (tester) async {
      filterForuiSemanticsAssertions();
      // Thursday's curry is in a cooking nobody has ticked.
      final week = _plannedWeek();
      final linked = week.copyWith(
        entries: [for (final e in week.entries) e.copyWith(cooking: 'c')],
      );
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: linked),
        recipes: _recipesRepo(null),
        cook: FakeCookPlanRepository.of([
          const PlannedRecipe(
            recipeId: 'r1',
            title: 'Weeknight Chicken Curry',
            servingsBase: 2,
            cookings: [
              PlannedCooking(
                id: 'c',
                meals: [
                  CoveredMeal(
                    dayOfWeek: 3,
                    mealSlot: 'Dinner',
                    portions: 1,
                    entryId: 'e1',
                  ),
                ],
              ),
            ],
          ),
        ]),
      );
      await tester.tap(find.text('add a meal').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weeknight Chicken Curry').last);
      await tester.pumpAndSettle();
      expect(find.byType(MealBatchStrip), findsOneWidget);
    });

    testWidgets("the slot is the one question, and it opens on the day's "
        'next unfilled default', (tester) async {
      // Thursday holds only a dinner, so the next meal nobody has planned is
      // its breakfast — not Dinner again.
      await openConfirm(tester);
      expect(find.text('SLOT'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MealSlotPicker),
          matching: find.text('Breakfast'),
        ),
        findsWidgets,
      );
      expect(find.text('to · Thursday'), findsOneWidget);
    });

    testWidgets('a day with its breakfast and lunch planned opens on Dinner', (
      tester,
    ) async {
      await openConfirm(
        tester,
        week: WeekPlan(
          id: 'w',
          weekStart: DateTime.utc(2026, 8, 24),
          entries: const [
            PlanEntry(
              id: 'e1',
              dayOfWeek: 3,
              mealSlot: 'Breakfast',
              recipeId: 'r1',
              recipeTitle: 'Weeknight Chicken Curry',
              eaterIds: ['m1'],
            ),
            PlanEntry(
              id: 'e2',
              dayOfWeek: 3,
              mealSlot: 'lunch',
              recipeId: 'r1',
              recipeTitle: 'Weeknight Chicken Curry',
              eaterIds: ['m1'],
            ),
          ],
        ),
      );
      expect(
        find.descendant(
          of: find.byType(MealSlotPicker),
          matching: find.text('Dinner'),
        ),
        findsWidgets,
      );
    });

    testWidgets('the custom-slot escape survives the split', (tester) async {
      await openConfirm(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(MealSlotPicker),
          matching: find.byIcon(FLucideIcons.plus),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Custom meal'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Brunch');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(MealSlotPicker),
          matching: find.text('Brunch'),
        ),
        findsWidgets,
      );
    });
  });

  testWidgets('one state: no Edit, and every day carries its add line', (
    tester,
  ) async {
    await _pumpWeek(tester, planning: _FakePlanningRepo(week: _plannedWeek()));

    expect(find.text('Thursday'), findsOneWidget);
    expect(find.text('Weeknight Chicken Curry'), findsOneWidget);
    // E1: the mode and its one control are gone — there is nothing to toggle.
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Done'), findsNothing);
    // E5: one line per day, in two wordings — the day with the meal invites
    // another, the days without say they are empty. Both are the same door.
    expect(find.text('add a meal'), findsWidgets);
    expect(find.text('nothing planned'), findsWidgets);
    // v2's dashed edit-only door is not resurrected under a new name.
    expect(find.text('Add a meal'), findsNothing);
  });

  testWidgets('the portions chip appears only when portions differ from the '
      'eater count', (tester) async {
    await _pumpWeek(tester, planning: _FakePlanningRepo(week: _plannedWeek()));
    // _plannedWeek()'s entry has two eaters and no override.
    expect(find.text('2 portions'), findsNothing);

    await _pumpWeek(
      tester,
      planning: _FakePlanningRepo(week: _plannedWeek(portions: 3)),
    );
    expect(find.text('3 portions'), findsOneWidget);
  });

  testWidgets(
    'the cook marker is read off the cook plan, and a single-meal cook gets '
    'none',
    (tester) async {
      // One recipe, two meals two days apart, keeping 4 days → ONE session
      // covering both: Monday cooks, Wednesday comes out of that batch.
      final plan = FakeCookPlanRepository.of([
        const PlannedRecipe(
          recipeId: 'r1',
          title: 'Weeknight Chicken Curry',
          servingsBase: 2,
          keepsForDays: 4,
          meals: [
            CoveredMeal(dayOfWeek: 0, mealSlot: 'Dinner', portions: 2),
            CoveredMeal(dayOfWeek: 2, mealSlot: 'Dinner', portions: 2),
          ],
        ),
      ]);
      // Pinned to Monday morning: an unticked batch cooks on its first meal
      // not yet behind today, so on a later weekday Monday is no cook day.
      final monday = WeekShape.monday.weekStartOf(DateTime.now());
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _batchedWeek()),
        cook: plan,
        extra: [
          clockProvider.overrideWithValue(
            () => DateTime(monday.year, monday.month, monday.day, 9),
          ),
        ],
      );

      expect(find.textContaining('batch of 4'), findsOneWidget);
      expect(find.text('from Monday\u2019s batch'), findsOneWidget);

      // A week whose only meal cooks for itself says nothing — "cooks today" on
      // every row would be noise.
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _plannedWeek()),
        extra: [
          clockProvider.overrideWithValue(
            () => DateTime(monday.year, monday.month, monday.day, 9),
          ),
        ],
      );
      expect(find.textContaining('batch of'), findsNothing);
    },
  );

  testWidgets('a meal from a fridge or freezer row says leftover where a cook '
      'marker would sit', (tester) async {
    // A plan that WOULD mark Wednesday as Monday's batch, so the leftover line
    // is the row's own rule and not an empty derivation.
    final plan = FakeCookPlanRepository.of([
      const PlannedRecipe(
        recipeId: 'r1',
        title: 'Weeknight Chicken Curry',
        servingsBase: 2,
        keepsForDays: 4,
        meals: [
          CoveredMeal(dayOfWeek: 0, mealSlot: 'Dinner', portions: 2),
          CoveredMeal(dayOfWeek: 2, mealSlot: 'Dinner', portions: 2),
        ],
      ),
    ]);
    final week = _batchedWeek();
    Future<void> pump(String place) => _pumpWeek(
      tester,
      planning: _FakePlanningRepo(
        week: week.copyWith(
          entries: [
            week.entries.first,
            week.entries.last.copyWith(cooking: 'lo'),
          ],
        ),
      ),
      cook: plan,
      extra: [
        leftoverRepositoryProvider.overrideWithValue(
          FakeLeftoverRepository(const [], {
            week.entries.last.id: LeftoverMeal(
              entryId: week.entries.last.id,
              day: DateTime(2026, 8, 26),
              portions: 2,
              place: place == 'freezer'
                  ? LeftoverPlace.freezer
                  : LeftoverPlace.fridge,
            ),
          }),
        ),
      ],
    );
    Color tagInk() => tester.widget<Text>(find.text('leftover')).style!.color!;

    await pump('freezer');
    expect(find.byType(LeftoverMealTag), findsOneWidget);
    expect(find.text('leftover'), findsOneWidget);
    expect(tagInk(), AnsiColors.chillInk);
    // The freezer's blue wears a snowflake, the fridge's green does not.
    expect(find.byIcon(FLucideIcons.snowflake), findsOneWidget);
    expect(find.text('from Monday\u2019s batch'), findsNothing);

    await pump('fridge');
    await tester.pumpAndSettle();
    expect(tagInk(), AnsiColors.herbDeep);
    expect(find.byIcon(FLucideIcons.snowflake), findsNothing);
  });

  testWidgets('a leftover meal that no longer adds up keeps its tag and warns '
      'in amber', (tester) async {
    final week = _batchedWeek();
    final wednesday = week.entries.last;
    await _pumpWeek(
      tester,
      planning: _FakePlanningRepo(
        week: week.copyWith(
          entries: [
            week.entries.first,
            wednesday.copyWith(cooking: 'lo'),
          ],
        ),
      ),
      extra: [
        leftoverRepositoryProvider.overrideWithValue(
          FakeLeftoverRepository(const [], {
            wednesday.id: LeftoverMeal(
              entryId: wednesday.id,
              day: DateTime(2026, 8, 26),
              portions: 2,
              place: LeftoverPlace.freezer,
              warning: LeftoverWarning.notEnoughLeft,
            ),
          }),
        ),
      ],
    );
    // The tag keeps the freezer's blue; the warning is amber on amber's own
    // ground, beside it, so it reads on the blue.
    final tag = tester.widget<Text>(find.text('leftover'));
    expect(tag.style!.color, AnsiColors.chillInk);
    final warning = find.text('not enough left');
    expect(tester.widget<Text>(warning).style!.color, AnsiColors.cautionInk);
    final ground = tester.widget<Container>(
      find.ancestor(of: warning, matching: find.byType(Container)).first,
    );
    expect((ground.decoration! as BoxDecoration).color, AnsiColors.caution);
  });

  testWidgets('the row has three targets: title \u2192 recipe, cluster \u2192 '
      'editor, \u2212 \u2192 gone', (tester) async {
    filterForuiSemanticsAssertions();
    late GoRouter router;
    await _pumpWeek(
      tester,
      planning: _FakePlanningRepo(week: _plannedWeek()),
      expose: (r) => router = r,
    );

    // E2 — the title opens the recipe it names, with no mode in the way, and
    // carries the week it is planned in: that is what lets the recipe page
    // offer "Edit for this week" beside its own Edit. A meal no batch covers
    // opens at its own portions.
    await tester.tap(find.text('Weeknight Chicken Curry'));
    await tester.pumpAndSettle();
    expect(
      router.state.uri.toString(),
      '/recipes/r1?week=${WeekShape.monday.keyOf(DateTime.now())}&servings=1',
    );
    expect(find.text('recipe r1'), findsOneWidget);

    router.go('/week');
    await tester.pumpAndSettle();

    // E7 — the avatar/portions cluster opens the editor, and the editor holds
    // the facts the row prints and nothing else: its slot (the gutter label),
    // who's eating and the portions. No day — a row's position is its day —
    // no route to the recipe and no remove: those are the row's other two
    // targets, not this sheet's job.
    await tester.tap(find.byType(EaterAvatarStack).first);
    await tester.pumpAndSettle();
    // Still the Week: the cluster opens a sheet, it does not navigate. The
    // path, not the whole location — the Week names the week on screen in its
    // own `?week=` (`week_in_the_location.dart`).
    expect(router.state.uri.path, '/week');
    expect(find.text('SLOT'), findsOneWidget);
    expect(find.text('WHO’S EATING'), findsOneWidget);
    expect(find.text('PORTIONS'), findsOneWidget);
    expect(find.text('DAY'), findsNothing);
    expect(find.text('DAY \u00b7 SLOT'), findsNothing);
    expect(find.text('Remove from the week'), findsNothing);
    expect(find.textContaining('Open '), findsNothing);
  });

  testWidgets("the editor's Slot field moves the meal in place: Lunch writes "
      'through, and the row re-sorts under LUNCH', (tester) async {
    filterForuiSemanticsAssertions();
    final repo = _LivePlanningRepo(_plannedWeek());
    await _pumpWeek(tester, planning: repo, expose: (_) {});
    expect(find.text('DINNER'), findsOneWidget);
    expect(find.text('LUNCH'), findsNothing);

    await tester.tap(find.byType(EaterAvatarStack).first);
    await tester.pumpAndSettle();
    expect(find.text('Thursday · dinner'), findsOneWidget);
    expect(find.text('SLOT'), findsOneWidget);

    // `FSelect.rich` builds a private subclass, so the select is found by
    // predicate rather than by type — as the ingredient form's tests do.
    await tester.tap(find.byWidgetPredicate((w) => w is FSelect<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunch').last);
    await tester.pumpAndSettle();

    // Written through on the pick, like the other two fields — no Save.
    expect(repo.slotWrites, [('e1', 'Lunch')]);
    // The sheet re-reads the live row, so it names the new slot itself…
    expect(find.text('Thursday · lunch'), findsOneWidget);
    // …and the row underneath has moved to the LUNCH gutter.
    expect(find.text('LUNCH'), findsOneWidget);
    expect(find.text('DINNER'), findsNothing);
  });

  testWidgets('the \u2212 removes the meal and the toast puts it '
      'back', (tester) async {
    filterForuiSemanticsAssertions();
    await _pumpWeek(
      tester,
      planning: _LivePlanningRepo(_plannedWeek()),
      expose: (_) {},
    );
    expect(find.text('Weeknight Chicken Curry'), findsOneWidget);

    // No confirm dialog stands between the tap and the removal (E3 refuses
    // one): the meal goes, and the undo is what makes that safe.
    await tester.tap(find.byIcon(FLucideIcons.minus).first);
    await tester.pumpAndSettle();
    expect(find.text('Weeknight Chicken Curry'), findsNothing);
    expect(find.text('Add the first meal'), findsOneWidget);

    // The toast names what went and what would come back — an undo you
    // cannot audit is a promise, not a control.
    expect(
      find.text('Removed Weeknight Chicken Curry from Thursday.'),
      findsOneWidget,
    );
    expect(find.textContaining('dinner'), findsWidgets);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Weeknight Chicken Curry'), findsOneWidget);
  });

  group('the portion factor, said everywhere', () {
    const complete = RecipeMacroSummary(
      perServing: Macros(kcal: 500, protein: 30, carb: 40, fat: 20),
    );

    // E7: the editor is opened by tapping the avatar/portions cluster, not
    // by tapping the meal — the row's title is the recipe's door now.
    Future<void> openEntrySheet(WidgetTester tester, {int? portions}) async {
      filterForuiSemanticsAssertions();
      late GoRouter router;
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _plannedWeek(eaters: const ['m1', 'm2'], portions: portions),
          roster: _factoredRoster,
        ),
        expose: (r) => router = r,
      );
      router.go('/week');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(EaterAvatarStack).first);
      await tester.pumpAndSettle();
      expect(find.text('WHO’S EATING'), findsOneWidget);
    }

    testWidgets('the Portions row says the fraction and who makes it up', (
      tester,
    ) async {
      await openEntrySheet(tester);
      expect(find.text('1¾ portions'), findsOneWidget);
      expect(find.text('Ada 1 · Jun ¾ · their usual'), findsOneWidget);
      // The stepper's box reads the same fraction — never 1.75.
      expect(find.text('1¾'), findsOneWidget);
      expect(find.textContaining('1.75'), findsNothing);
    });

    testWidgets('an override stays whole and its small print names the figure '
        'it replaced', (tester) async {
      await openEntrySheet(tester, portions: 3);
      // Twice: the grid's chip behind the sheet, and the sheet's own row.
      expect(find.text('3 portions'), findsNWidgets(2));
      expect(
        find.text('overrides the eaters’ 1¾ · Ada 1 · Jun ¾'),
        findsOneWidget,
      );
    });

    testWidgets('the grid’s portions chip is the override, absent while the '
        'eaters’ own fraction is the demand', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _plannedWeek(eaters: const ['m1', 'm2']),
          roster: _factoredRoster,
        ),
      );
      expect(find.byType(PortionsChip), findsNothing);
    });

    testWidgets('the lens weights by the factor and names its denominator', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _plannedWeek(eaters: const ['m1', 'm2']),
          roster: _factoredRoster,
        ),
        recipes: _recipesRepo(complete),
      );

      // Everyone: 1¾ servings × 500, and the meal count alone.
      expect(macroTextContaining('875 kcal'), findsWidgets);
      expect(find.text('1 meal'), findsWidgets);
      expect(find.textContaining('of 1¾ portions'), findsNothing);

      await tester.tap(find.text('Jun'));
      await tester.pumpAndSettle();
      // Jun: ¾ × 500, and the denominator named beside the meal count.
      expect(macroTextContaining('375 kcal'), findsWidgets);
      expect(find.text('1 meal · Jun · ¾ of 1¾ portions'), findsWidgets);
      expect(macroTextContaining('875 kcal'), findsNothing);
    });

    testWidgets('the lens opens on whoever is signed in, and Everyone is still '
        'a tap away', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _plannedWeek(eaters: const ['m1', 'm2']),
          roster: _factoredRoster,
        ),
        recipes: _recipesRepo(complete),
        extra: [currentMemberIdProvider.overrideWithValue('m1')],
      );

      // Ada's phone: her one serving, not the household's 1¾.
      expect(macroTextContaining('500 kcal'), findsWidgets);
      expect(find.textContaining('1 meal · Ada'), findsWidgets);
      expect(macroTextContaining('875 kcal'), findsNothing);

      await tester.tap(find.text('Everyone'));
      await tester.pumpAndSettle();
      expect(macroTextContaining('875 kcal'), findsWidgets);
      expect(find.text('1 meal'), findsWidgets);
    });

    testWidgets('a signed-in member the roster does not hold yet reads as '
        'Everyone', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _plannedWeek(eaters: const ['m1', 'm2']),
          roster: _factoredRoster,
        ),
        recipes: _recipesRepo(complete),
        extra: [currentMemberIdProvider.overrideWithValue('m9')],
      );
      expect(macroTextContaining('875 kcal'), findsWidgets);
      expect(find.text('1 meal'), findsWidgets);
    });
  });

  // --- A row that is visibly not a recipe (step 8.14 / A-D5) ----------------

  group('a snack row', () {
    testWidgets('prints its amount where a cook marker would sit, and draws '
        'no shelf-life chip or batch hint', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _snackWeek()),
        recipes: _recipesRepo(null),
        // A plan that WOULD mark a recipe row, so an absent marker is the
        // snack's own rule and not an empty derivation.
        cook: FakeCookPlanRepository(),
      );

      expect(find.text('Protein bar'), findsOneWidget);
      expect(find.text('1 bar · 60 g'), findsOneWidget);
      expect(find.byType(CookMarkerLine), findsNothing);
      expect(find.textContaining('keeps'), findsNothing);
      expect(find.textContaining('batch'), findsNothing);
    });

    testWidgets('counts in the day total, multiplied by its eaters', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _snackWeek(eaters: ['m1', 'm2'])),
        recipes: _recipesRepo(null),
      );
      // 60 g of a 350 kcal/100 g bar = 210 per portion, two eaters.
      expect(macroTextContaining('420 kcal'), findsWidgets);
    });

    testWidgets('a stub row draws no number and says so in a stub '
        'line’s own words', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _snackWeek(macros: null)),
        recipes: _recipesRepo(null),
      );
      expect(macroTextContaining('0 kcal'), findsNothing);
      expect(find.textContaining('· stub'), findsWidgets);
    });

    testWidgets('an amount-less snack names that state rather than nothing', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(
          week: _snackWeek(quantity: null, unit: null, measure: null),
        ),
        recipes: _recipesRepo(null),
      );
      expect(find.text('no amount'), findsOneWidget);
      expect(find.textContaining('no amount'), findsWidgets);
    });
  });

  group('noting a meal eaten out', () {
    /// Drives the add flow from Thursday to the confirm sheet, through the
    /// picker's third answer: nothing in this suite's Library or vocabulary
    /// matches the words, which is the condition the answer appears under.
    Future<_FakePlanningRepo> openNoteIt(WidgetTester tester) async {
      filterForuiSemanticsAssertions();
      final planning = _FakePlanningRepo(week: _plannedWeek());
      await _pumpWeek(tester, planning: planning, recipes: _recipesRepo(null));
      await tester.tap(find.text('add a meal').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Office lunch');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('note “'));
      await tester.pumpAndSettle();
      return planning;
    }

    testWidgets('the confirm sheet keeps the three shared questions and adds '
        'one optional fold', (tester) async {
      await openNoteIt(tester);

      expect(find.text('Add to plan'), findsOneWidget);
      expect(find.text('Office lunch'), findsOneWidget);
      expect(find.textContaining('not cooked, not bought'), findsOneWidget);
      expect(find.text('SLOT'), findsOneWidget);
      expect(find.text('WHO’S EATING'), findsOneWidget);
      expect(find.text('PORTIONS'), findsOneWidget);
      expect(find.text('MACROS · PER PORTION'), findsOneWidget);
      expect(find.text('optional'), findsOneWidget);
      // No batch cue: nothing about this meal is cooked.
      expect(find.textContaining('batch'), findsNothing);
      expect(find.textContaining('keeps'), findsNothing);
    });

    testWidgets('left empty, the meal is still placed — and is not counted', (
      tester,
    ) async {
      final planning = await openNoteIt(tester);
      expect(
        find.text('fill in all four or none'),
        findsNothing,
        reason: 'a blank fold is fine as it is, so it says nothing',
      );

      await _addFromTheSheet(tester);

      final written = planning.outEntries.single;
      expect(written.label, 'Office lunch');
      expect(written.macros, isNull, reason: 'a blank is never a zero');
      expect(written.dayOfWeek, 3);
      expect(written.mealSlot, 'Breakfast');
      expect(written.eaterIds, ['m1', 'm2']);
      expect(planning.ingredientEntries, isEmpty);
    });

    testWidgets('the figures typed into the fold are what is stored, per '
        'portion', (tester) async {
      final planning = await openNoteIt(tester);

      await _typeMacro(tester, 'kcal', '620');
      await _typeMacro(tester, 'protein', '42');
      await _typeMacro(tester, 'carb', '55');
      await _typeMacro(tester, 'fat', '24');
      expect(find.text('fill in all four or none'), findsNothing);

      await _addFromTheSheet(tester);

      final written = planning.outEntries.single.macros!;
      expect(written.kcal, 620);
      expect(written.protein, 42);
      expect(written.carb, 55);
      expect(written.fat, 24);
      expect(written.fiber, isNull, reason: 'a fifth cell only if typed');
    });

    testWidgets('a panel with a hole in it is not stated, and says so', (
      tester,
    ) async {
      final planning = await openNoteIt(tester);

      await _typeMacro(tester, 'kcal', '620');
      expect(find.text('fill in all four or none'), findsOneWidget);

      await _addFromTheSheet(tester);
      expect(planning.outEntries.single.macros, isNull);
    });
  });

  group('a meal eaten out', () {
    testWidgets('prints the out tag and its figures where a cook marker would '
        'sit, and draws no cook marker at all', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _outWeek()),
        recipes: _recipesRepo(null),
        // A plan that WOULD mark a recipe row, so an absent marker is this
        // meal's own rule and not an empty derivation.
        cook: FakeCookPlanRepository(),
      );

      expect(find.text('Office lunch'), findsOneWidget);
      expect(find.byType(OutTag), findsOneWidget);
      expect(find.text('620 kcal · 42P · as stated'), findsOneWidget);
      expect(find.byType(CookMarkerLine), findsNothing);
      expect(find.textContaining('keeps'), findsNothing);
      expect(find.textContaining('batch'), findsNothing);
    });

    testWidgets('counts in the day total, multiplied by its eaters', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _outWeek(eaters: ['m1', 'm2'])),
        recipes: _recipesRepo(null),
      );
      // 620 kcal is one plate; two people each had one.
      expect(
        macroTextContaining('${formatMacroNumber(1240)} kcal'),
        findsWidgets,
      );
      expect(macroTextContaining('84P'), findsWidgets);
    });

    testWidgets('unstated figures draw no number, and the day names the meal '
        'it left out', (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _outWeek(macros: null)),
        recipes: _recipesRepo(null),
      );

      expect(find.text('macros not stated'), findsOneWidget);
      expect(macroTextContaining('0 kcal'), findsNothing);
      expect(
        find.textContaining('Office lunch \u00b7 macros not stated'),
        findsWidgets,
      );
    });

    testWidgets('opens no page — there is nothing behind the words', (
      tester,
    ) async {
      late GoRouter router;
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: _outWeek()),
        recipes: _recipesRepo(null),
        expose: (r) => router = r,
      );

      expect(mealTitleRoute(_outWeek().entries.single, weekKey: 'k'), isNull);
      await tester.tap(find.text('Office lunch'));
      await tester.pumpAndSettle();
      // Still the Week: nothing was pushed under the words.
      expect(router.state.uri.path, '/week');
      expect(find.text('Office lunch'), findsOneWidget);
    });

    testWidgets('the \u2212 removes it like any meal, and the undo puts its '
        'words and figures back', (tester) async {
      filterForuiSemanticsAssertions();
      final planning = _LiveOutRepo(_outWeek());
      await _pumpWeek(
        tester,
        planning: planning,
        recipes: _recipesRepo(null),
        expose: (_) {},
      );

      await tester.tap(find.byIcon(FLucideIcons.minus).first);
      await tester.pumpAndSettle();
      expect(find.text('Office lunch'), findsNothing);
      expect(find.text('Removed Office lunch from Thursday.'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      // The same row comes back, words, figures and all.
      expect(planning.restores, [_outWeek().entries.single.id]);
      expect(find.text('Office lunch'), findsOneWidget);
      expect(planning.outEntries, isEmpty);
    });
  });

  group('the household first day of the week', () {
    /// One meal at [offset] of the viewed week — the same fixture under both
    /// shapes, so what moves is the shape and nothing else.
    WeekPlan weekWithMealAt(int offset) => WeekPlan(
      id: 'w',
      weekStart: DateTime.utc(2026, 8, 23),
      entries: [
        PlanEntry(
          id: 'e1',
          dayOfWeek: offset,
          mealSlot: 'Dinner',
          recipeId: 'r1',
          recipeTitle: 'Weeknight Chicken Curry',
          eaterIds: const ['m1'],
        ),
      ],
    );

    /// The day card for a full weekday name — its nearest enclosing Column,
    /// the same handle the smoke driver uses.
    Finder dayCardOf(String day) =>
        find.ancestor(of: find.text(day), matching: find.byType(Column)).first;

    testWidgets('a Sunday-start household heads the week with Sunday, and '
        "puts that Sunday's dinner in it", (tester) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: weekWithMealAt(0)),
        shape: WeekShape.sunday,
      );

      // Offset 0 is the top card, and under this shape offset 0 is a Sunday —
      // so the meal the shop was done for that morning heads its own week
      // instead of trailing the one that is ending.
      expect(find.text('Sunday'), findsOneWidget);
      expect(
        find.descendant(
          of: dayCardOf('Sunday'),
          matching: find.text('Weeknight Chicken Curry'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Sunday')).dy,
        lessThan(tester.getTopLeft(find.text('Monday')).dy),
      );
    });

    testWidgets('a Monday-start household reads exactly as it did', (
      tester,
    ) async {
      await _pumpWeek(
        tester,
        planning: _FakePlanningRepo(week: weekWithMealAt(3)),
      );

      // The top card is Monday, and offset 3 is still Thursday.
      expect(find.text('Monday'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Monday')).dy,
        lessThan(tester.getTopLeft(find.text('Tuesday')).dy),
      );
      await tester.dragUntilVisible(
        find.text('Thursday'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: dayCardOf('Thursday'),
          matching: find.text('Weeknight Chicken Curry'),
        ),
        findsOneWidget,
      );
    });
  });

  group('who ate it', () {
    // The fixture's dinner is Thursday 27 Aug; the phone is Ada's (m1).
    final thursdayEvening = DateTime(2026, 8, 27, 19, 42);

    Future<_FakePlanningRepo> pumpTickable(
      WidgetTester tester, {
      required WeekPlan week,
      String? me = 'm1',
      DateTime? now,
    }) async {
      final planning = _FakePlanningRepo(week: week);
      await _pumpWeek(
        tester,
        planning: planning,
        extra: [
          currentMemberIdProvider.overrideWithValue(me),
          clockProvider.overrideWithValue(() => now ?? thursdayEvening),
        ],
      );
      return planning;
    }

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel(RegExp('^Who is eating')));
      await tester.pumpAndSettle();
    }

    testWidgets('a tick is a small mark on that person\u2019s avatar', (
      tester,
    ) async {
      final week = _plannedWeek(eaters: const ['m1', 'm2']);
      await pumpTickable(
        tester,
        week: week.copyWith(
          entries: [
            week.entries.single.copyWith(eatenAt: {'m2': thursdayEvening}),
          ],
        ),
      );
      expect(find.byKey(const ValueKey('ate-m2')), findsOneWidget);
      expect(find.byKey(const ValueKey('ate-m1')), findsNothing);
    });

    testWidgets('on the meal\u2019s day the sheet asks one question, and Ate '
        'this is written for this phone\u2019s member at the time', (
      tester,
    ) async {
      filterForuiSemanticsAssertions();
      final planning = await pumpTickable(tester, week: _plannedWeek());
      await openSheet(tester);
      expect(find.text('Ate this'), findsOneWidget);
      expect(find.text('Something else'), findsOneWidget);

      await tester.tap(find.text('Ate this'));
      await tester.pumpAndSettle();
      expect(planning.eatenWrites, [('e1', 'm1', thursdayEvening)]);
    });

    testWidgets('a tick on a later day lands on the meal\u2019s own day', (
      tester,
    ) async {
      filterForuiSemanticsAssertions();
      final planning = await pumpTickable(
        tester,
        week: _plannedWeek(),
        now: DateTime(2026, 8, 29, 9, 15),
      );
      await openSheet(tester);
      await tester.tap(find.text('Ate this'));
      await tester.pumpAndSettle();
      expect(planning.eatenWrites.single.$3, DateTime(2026, 8, 27, 9, 15));
    });

    group('a meal from a leftover', () {
      Future<_FakePlanningRepo> pumpLeftover(
        WidgetTester tester, {
        required DateTime now,
      }) async {
        final week = _plannedWeek();
        final planning = _FakePlanningRepo(
          week: week.copyWith(
            entries: [week.entries.single.copyWith(cooking: 'lo')],
          ),
        );
        await _pumpWeek(
          tester,
          planning: planning,
          // Routed, with the toaster above: Cook fresh instead says so.
          expose: (_) {},
          extra: [
            currentMemberIdProvider.overrideWithValue('m1'),
            clockProvider.overrideWithValue(() => now),
            leftoverRepositoryProvider.overrideWithValue(
              FakeLeftoverRepository([
                Leftover(
                  id: 'lo',
                  place: LeftoverPlace.fridge,
                  recipeId: 'r1',
                  title: 'Weeknight Chicken Curry',
                  since: DateTime(2026, 8, 25),
                  goodUntil: DateTime(2026, 8, 29),
                  planned: 1,
                  meals: [
                    LeftoverMeal(
                      entryId: 'e1',
                      day: DateTime(2026, 8, 27),
                      portions: 1,
                      place: LeftoverPlace.fridge,
                    ),
                  ],
                  box: 1,
                ),
              ]),
            ),
          ],
        );
        return planning;
      }

      testWidgets('before its day: says where it comes from, and Cook fresh '
          'instead is one tap', (tester) async {
        filterForuiSemanticsAssertions();
        final planning = await pumpLeftover(
          tester,
          now: DateTime(2026, 8, 26, 12),
        );
        await openSheet(tester);
        expect(find.text('cooked Tue'), findsOneWidget);
        expect(find.text('Ate this'), findsNothing);
        await tester.tap(find.text('Cook fresh instead'));
        await tester.pumpAndSettle();
        expect(planning.cookedFresh, ['e1']);
      });

      testWidgets('from its day on: Ate this, never Cook fresh instead', (
        tester,
      ) async {
        filterForuiSemanticsAssertions();
        await pumpLeftover(tester, now: thursdayEvening);
        await openSheet(tester);
        expect(find.text('Ate this'), findsOneWidget);
        expect(find.text('Cook fresh instead'), findsNothing);
      });
    });

    testWidgets('a meal still to come offers no tick', (tester) async {
      await pumpTickable(
        tester,
        week: _plannedWeek(),
        now: DateTime(2026, 8, 26, 12),
      );
      await openSheet(tester);
      expect(find.text('Ate this'), findsNothing);
      // The rest of the sheet is as it was.
      expect(
        find.textContaining(RegExp('who.s eating', caseSensitive: false)),
        findsOneWidget,
      );
    });

    testWidgets('nobody is ticked for: not a meal I am not eating, and not '
        'while this phone does not know who it is', (tester) async {
      await pumpTickable(tester, week: _plannedWeek(eaters: const ['m2']));
      await openSheet(tester);
      expect(find.text('Ate this'), findsNothing);
    });

    testWidgets('an unknown member sees no tick either', (tester) async {
      await pumpTickable(tester, week: _plannedWeek(), me: null);
      await openSheet(tester);
      expect(find.text('Ate this'), findsNothing);
    });

    testWidgets('a ticked meal is one line with its time, and the cross '
        'unticks', (tester) async {
      filterForuiSemanticsAssertions();
      final week = _plannedWeek();
      final planning = await pumpTickable(
        tester,
        week: week.copyWith(
          entries: [
            week.entries.single.copyWith(eatenAt: {'m1': thursdayEvening}),
          ],
        ),
      );
      await openSheet(tester);
      expect(find.text('19:42 \u203a'), findsOneWidget);
      // The question is answered, so it is not asked again.
      expect(find.text('Something else'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Not eaten'));
      await tester.pumpAndSettle();
      expect(planning.eatenWrites, [('e1', 'm1', null)]);
    });
  });

  group('what I had instead', () {
    final thursdayEvening = DateTime(2026, 8, 27, 19, 42);

    WeekPlan swappedWeek({String had = 'm1'}) {
      final week = _plannedWeek(eaters: const ['m1', 'm2']);
      return week.copyWith(
        entries: [
          week.entries.single.copyWith(
            had: {
              had: PlanEntry(
                id: 's1',
                dayOfWeek: 3,
                mealSlot: 'Dinner',
                label: 'Pizza with work',
                eaterIds: [had],
                insteadOf: 'e1',
                createdAt: DateTime(2026, 8, 27, 20, 5),
              ),
            },
          ),
        ],
      );
    }

    Future<_FakePlanningRepo> pump(WidgetTester tester, WeekPlan week) async {
      final planning = _FakePlanningRepo(week: week);
      await _pumpWeek(
        tester,
        planning: planning,
        extra: [
          currentMemberIdProvider.overrideWithValue('m1'),
          clockProvider.overrideWithValue(() => thursdayEvening),
        ],
      );
      return planning;
    }

    TextDecoration? titleDecoration(WidgetTester tester) => tester
        .widget<Text>(find.text('Weeknight Chicken Curry'))
        .style
        ?.decoration;

    testWidgets('mine shows on my avatar and under the title, which is '
        'crossed out', (tester) async {
      await pump(tester, swappedWeek());
      expect(find.byKey(const ValueKey('swapped-m1')), findsOneWidget);
      expect(find.text('Pizza with work'), findsOneWidget);
      expect(titleDecoration(tester), TextDecoration.lineThrough);
    });

    testWidgets('a partner\u2019s shows as a swap on their avatar, never '
        'what they had', (tester) async {
      await pump(tester, swappedWeek(had: 'm2'));
      expect(find.byKey(const ValueKey('swapped-m2')), findsOneWidget);
      expect(find.byKey(const ValueKey('swapped-m1')), findsNothing);
      expect(find.text('Pizza with work'), findsNothing);
      expect(titleDecoration(tester), isNot(TextDecoration.lineThrough));
    });

    testWidgets('two eaters: one ticked, the other had something else; this '
        'phone sees both answers', (tester) async {
      final week = swappedWeek(had: 'm2');
      final entry = week.entries.single;
      await pump(
        tester,
        week.copyWith(
          entries: [
            entry.copyWith(eatenAt: {'m1': DateTime(2026, 8, 27, 19)}),
          ],
        ),
      );
      expect(find.byKey(const ValueKey('ate-m1')), findsOneWidget);
      expect(find.byKey(const ValueKey('swapped-m2')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'ate it\. .* had something else$')),
        findsOneWidget,
      );
    });

    testWidgets('the sheet says it as one line, the plan crossed out, with '
        'its time, and the cross takes it back', (tester) async {
      filterForuiSemanticsAssertions();
      final planning = await pump(tester, swappedWeek());
      await tester.tap(find.bySemanticsLabel(RegExp('^Who is eating')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Weeknight Chicken Curry  \u2192  Pizza with work',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('20:05 \u203a'), findsOneWidget);
      expect(find.text('Ate this'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Had nothing else'));
      await tester.pumpAndSettle();
      expect(planning.insteadWrites, [('e1', 'm1', null)]);
    });

    testWidgets('a meal not answered offers Something else', (tester) async {
      await pump(tester, _plannedWeek());
      await tester.tap(find.bySemanticsLabel(RegExp('^Who is eating')));
      await tester.pumpAndSettle();
      expect(find.text('Something else'), findsOneWidget);
    });
  });

  group('a meal title opens its recipe at its cooking', () {
    /// The Monday of the week on screen, at nine: the meals below are all
    /// ahead, so nothing about the batch depends on the day the test runs.
    final monday = WeekShape.monday
        .weekStartOf(DateTime.now())
        .add(const Duration(hours: 9));

    /// The curry on Monday (one portion) and Thursday (two), as one week.
    final week = WeekPlan(
      id: 'w',
      weekStart: WeekShape.monday.weekStartOf(monday),
      entries: const [
        PlanEntry(
          id: 'e1',
          dayOfWeek: 0,
          mealSlot: 'Dinner',
          recipeId: 'r1',
          recipeTitle: 'Weeknight Chicken Curry',
          eaterIds: ['m1'],
        ),
        PlanEntry(
          id: 'e2',
          dayOfWeek: 3,
          mealSlot: 'Lunch',
          recipeId: 'r1',
          recipeTitle: 'Weeknight Chicken Curry',
          eaterIds: ['m1'],
          portions: 2,
        ),
      ],
    );

    /// The Week and the real recipe page under one router, over [cook].
    Future<GoRouter> pumpWeekToPage(
      WidgetTester tester,
      CookPlanRepository cook,
    ) async {
      filterForuiSemanticsAssertions();
      late GoRouter router;
      await tester.pumpWidget(
        routedHost(
          initial: '/week',
          overrides: _withCook([
            clockProvider.overrideWithValue(() => monday),
            planningRepositoryProvider.overrideWithValue(
              _FakePlanningRepo(week: week),
            ),
            recipeRepositoryProvider.overrideWithValue(
              FakeRecipeRepository(
                summaries: const [
                  RecipeSummary(
                    id: 'r1',
                    title: 'Weeknight Chicken Curry',
                    servingsBase: 2,
                  ),
                ],
                recipe: const Recipe(
                  id: 'r1',
                  title: 'Weeknight Chicken Curry',
                  servingsBase: 2,
                ),
              ),
            ),
          ], cook),
          expose: (r) => router = r,
          routes: {
            '/week': (_, _) => const WeekView(),
            '/recipes/:id': (_, state) => RecipeView(
              recipeId: state.pathParameters['id']!,
              weekKey: state.uri.queryParameters['week'],
              arrivalServings: servingsFromQuery(
                state.uri.queryParameters['servings'],
              ),
            ),
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weeknight Chicken Curry').first);
      await tester.pumpAndSettle();
      return router;
    }

    CoveredMeal meal(String id, int day, double portions) => CoveredMeal(
      dayOfWeek: day,
      mealSlot: 'Dinner',
      portions: portions,
      entryId: id,
    );

    testWidgets('the whole pot, not just this meal', (tester) async {
      final router = await pumpWeekToPage(
        tester,
        FakeCookPlanRepository.of([
          PlannedRecipe(
            recipeId: 'r1',
            title: 'Weeknight Chicken Curry',
            servingsBase: 2,
            meals: [meal('e1', 0, 1), meal('e2', 3, 2)],
          ),
        ]),
      );
      // Monday's title opens at Thursday's portions too: one pot.
      expect(
        router.state.uri.toString(),
        '/recipes/r1?week=${WeekShape.monday.keyOf(monday)}&servings=3',
      );
      expect(find.text('3 servings'), findsOneWidget);
    });

    testWidgets('a whole batch rounds the pot up', (tester) async {
      final router = await pumpWeekToPage(
        tester,
        FakeCookPlanRepository.of([
          PlannedRecipe(
            recipeId: 'r1',
            title: 'Weeknight Chicken Curry',
            servingsBase: 2,
            cookings: [
              PlannedCooking(
                id: 'e1',
                wholeBatch: true,
                meals: [meal('e1', 0, 1), meal('e2', 3, 2)],
              ),
            ],
          ),
        ]),
      );
      // Three portions planned, cooked as two whole batches of two.
      expect(router.state.uri.queryParameters['servings'], '4');
      expect(find.text('4 servings'), findsOneWidget);
    });
  });

  group("the tour's week.add", () {
    // A Wednesday, in the week of Monday 7 December.
    final wednesday = DateTime(2026, 12, 9, 12);
    final monday = DateTime.utc(2026, 12, 7);

    // The real faces, so the lens row fits a 402-point phone as it does on one.
    setUpAll(loadAnsiFonts);

    final anchors = find.byWidgetPredicate(
      (w) => w is TourAnchor && w.id == 'week.add',
    );

    /// The phone Week, tall enough that all seven cards are built, so a
    /// second anchor could not hide below the list's cache.
    Future<void> pumpPhone(WidgetTester tester, DateTime weekStart) async {
      tester.view
        ..physicalSize = const Size(402, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpWeek(
        tester,
        extra: [
          clockProvider.overrideWithValue(() => wednesday),
          viewedWeekStartProvider.overrideWithBuild((ref, _) => weekStart),
        ],
      );
      expect(find.byType(AddMealLine), findsNWidgets(7));
    }

    /// Whether the one anchor sits on [day]'s card: below its name, above the
    /// next day's.
    void expectOn(WidgetTester tester, String day, String next) {
      expect(anchors, findsOneWidget);
      final y = tester.getTopLeft(anchors).dy;
      expect(y, greaterThan(tester.getTopLeft(find.text(day)).dy));
      expect(y, lessThan(tester.getTopLeft(find.text(next)).dy));
    }

    testWidgets("is carried by today's add line alone", (tester) async {
      await pumpPhone(tester, monday);
      expectOn(tester, 'Wednesday', 'Thursday');
    });

    testWidgets("is the first day's add line in a week without today", (
      tester,
    ) async {
      await pumpPhone(tester, monday.add(const Duration(days: 7)));
      expectOn(tester, 'Monday', 'Tuesday');
    });

    testWidgets("today's new feast is the tour's week.feast, with no feast "
        'planned', (tester) async {
      await pumpPhone(tester, monday);
      final feast = find.byWidgetPredicate(
        (w) => w is TourAnchor && w.id == 'week.feast',
      );

      expect(feast, findsOneWidget);
      expect(
        find.descendant(of: feast, matching: find.text('new feast')),
        findsOneWidget,
      );
      // Inside the one week.add: the same line, today's card.
      expect(find.descendant(of: anchors, matching: feast), findsOneWidget);
      // An empty week: the line reads `nothing planned`, and the door is
      // still there.
      expect(
        find.descendant(of: anchors, matching: find.text('nothing planned')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: feast, matching: find.text('nothing planned')),
        findsNothing,
        reason: 'the hole is the door alone, not the whole line',
      );
    });
  });
}
