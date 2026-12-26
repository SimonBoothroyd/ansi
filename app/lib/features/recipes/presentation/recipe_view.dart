/// The recipe page: grouped ingredients that scale live with a servings
/// control, the method, and the per-serving macro panel ([RecipeMacroPanel]).
///
/// Tabs on a phone (plus "Used in · N" while other recipes list this one as a
/// component); two columns with no tabs at [AnsiLayout.expanded], built from
/// the same widgets. Opened from a week that cooks it (`?week=`), the
/// ingredients show that week's effective lines, an optional one an ordinary
/// row in its own group with its `optional` pill as the switch
/// ([OptionalPick]) and the step that uses it quoted, and the method greys
/// what was not picked. Opened from *Add to plan* (`?choose=`), the picks are
/// that sheet's, written with Add. Opened from a cooking
/// (`?servings=`, from Cook or a Week meal), the servings start at that
/// cooking's amount.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/units/macros.dart';
import '../../../core/units/portions.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_error_state.dart';
import '../../../shared/ansi_layout.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_spinner.dart';
import '../../../shared/ansi_stepper_row.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/cost_words.dart';
import '../../../shared/format.dart';
import '../../../shared/freshness_bar.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/incomplete_macros.dart';
import '../../../shared/method_step_text.dart';
import '../../../shared/write.dart';
import '../../account/data/household_providers.dart';
import '../../ask/domain/ask_screen.dart';
import '../../ask/presentation/ask_sheet.dart';
import '../../ingredients/domain/price.dart';
import '../../ingredients/presentation/ingredient_detail_view.dart'
    show ingredientDetailRoute;
import '../../planning/data/planning_providers.dart';
import '../../planning/presentation/week_recipe_band.dart';
import '../../planning/presentation/week_variant_format.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../share/data/share_providers.dart';
import '../../share/presentation/share_actions.dart';
import '../../timers/data/timer_providers.dart';
import '../../timers/domain/cook_timer.dart';
import '../../timers/presentation/timer_sheet.dart';
import '../data/recipe_providers.dart';
import '../domain/effective_lines.dart';
import '../domain/figure_basis.dart';
import '../domain/line_display.dart';
import '../domain/line_override.dart';
import '../domain/method_step.dart';
import '../domain/method_uses.dart';
import '../domain/optional_choices.dart';
import '../domain/recipe.dart';
import '../domain/recipe_cost.dart';
import '../domain/recipe_macros.dart';
import '../domain/recipe_repository.dart';
import '../domain/scaling.dart';
import 'component_format.dart';
import 'ingredient_line.dart';
import 'optional_reveal.dart';
import 'recipe_chip.dart';
import 'recipe_cost_panel.dart';
import 'recipe_macro_panel.dart';
import 'recipe_view_models.dart';

class RecipeView extends ConsumerWidget {
  const RecipeView({
    required this.recipeId,
    this.weekKey,
    this.step,
    this.arrivalServings,
    this.arrivalBatches,
    this.choosingDay,
    super.key,
  });

  final String recipeId;

  /// The servings to open at (`?servings=N`): the amount of the cooking this
  /// page was opened from. Null from anywhere else, which opens at the
  /// recipe's own servings.
  final double? arrivalServings;

  /// The batches to open at (`?batches=N`), for a cooking counted in batches:
  /// one made ahead, or of a recipe that says no servings. It wins over
  /// [arrivalServings].
  final double? arrivalBatches;

  /// The day a meal is being added on (`?choose=N`): the page was opened from
  /// *Add to plan* to pick optional ingredients, before that meal exists.
  final int? choosingDay;

  /// The method step to open on (`?step=N`, from 0): a timer's dock row or
  /// notification asked for it.
  final int? step;

  /// The week this page was opened from (`?week=YYYY-MM-DD`). Null from the
  /// Library, and treated as null when that week does not plan this recipe; see
  /// [_RecipeBody].
  final String? weekKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recipeByIdProvider(recipeId));

    return async.when(
      loading: () => const FScaffold(child: Center(child: AnsiSpinner())),
      error: (e, st) => FScaffold(
        child: AnsiErrorState(
          what: 'this recipe',
          error: e,
          stackTrace: st,
          onRetry: () => ref.invalidate(recipeByIdProvider(recipeId)),
        ),
      ),
      data: (recipe) => recipe == null
          ? FScaffold(
              child: Center(
                child: Text(
                  'Recipe not found',
                  style: ansiSerif(size: AnsiType.heading),
                ),
              ),
            )
          : _RecipeBody(
              recipe: recipe,
              weekKey: weekKey,
              step: step,
              arrivalServings: arrivalServings,
              arrivalBatches: arrivalBatches,
              choosingDay: choosingDay,
            ),
    );
  }
}

class _RecipeBody extends HookConsumerWidget {
  const _RecipeBody({
    required this.recipe,
    this.weekKey,
    this.step,
    this.arrivalServings,
    this.arrivalBatches,
    this.choosingDay,
  });

  final Recipe recipe;

  /// See [RecipeView.weekKey].
  final String? weekKey;

  /// See [RecipeView.step].
  final int? step;

  /// See [RecipeView.choosingDay].
  final int? choosingDay;

  /// See [RecipeView.arrivalServings].
  final double? arrivalServings;

  /// See [RecipeView.arrivalBatches].
  final double? arrivalBatches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Held in a provider rather than the page so Ansi can read the servings
    // on screen and move them; null until the stepper moves, or until an
    // arrival at a cooking's amount seeds it.
    // Batches, for a recipe that does not say what it serves; servings asked
    // for on arrival mean nothing to one.
    final batches = arrivalBatches;
    final arrival = batches != null
        ? batches * writtenCountOf(recipe)
        : recipe.servingsBase == null
        ? null
        : arrivalServings;
    final servings =
        ref.watch(recipeServingsProvider(recipe.id)) ??
        arrival ??
        writtenCountOf(recipe);
    final servingsNotifier = ref.read(
      recipeServingsProvider(recipe.id).notifier,
    );
    void setServings(double v) => servingsNotifier.set(v);
    // The arrival's amount is written once, so Ansi reads the number on
    // screen; from then on the stepper and Ansi move it as they always have.
    // After the frame, because a provider cannot change while widgets build.
    // A recipe that starts or stops saying its servings counts in something
    // else from there, so a count held in the old one is let go.
    final inBatches = recipe.servingsBase == null;
    final countedInBatches = useRef(inBatches);
    useEffect(() {
      final seed = arrival;
      if (seed != null) {
        scheduleMicrotask(() => servingsNotifier.set(seed));
      } else if (countedInBatches.value != inBatches) {
        scheduleMicrotask(servingsNotifier.reset);
      }
      countedInBatches.value = inBatches;
      return null;
    }, [recipe.id, arrival, inBatches]);
    // Opened at a timer's step, the page opens on the method.
    final tab = useState(step == null ? 0 : 1);
    // What the cook has ticked off in the method. Page-local and unsynced, and
    // gone when the page closes — a timer still running keeps no ticks. The
    // keys are positional (`s2`, `s2:c0`, see [_MethodTab]).
    final struck = useState(const <String>{});
    void toggleStruck(String key) {
      final next = {...struck.value};
      if (!next.remove(key)) next.add(key);
      struck.value = next;
    }

    // A step asked for — by `?step=`, or by a dock row tapped while this page
    // is on screen — is shown: the method tab, scrolled to it.
    final stepKeys = useMemoized(() => <int, GlobalKey>{}, [recipe.id]);
    void showStep(int index) {
      tab.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = stepKeys[index]?.currentContext;
        if (target == null || !target.mounted) return;
        unawaited(
          Scrollable.ensureVisible(
            target,
            alignment: 0.2,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          ),
        );
      });
    }

    useEffect(() {
      final asked = step;
      if (asked != null) showStep(asked);
      return null;
    }, [step]);
    ref.listen(methodStepFocusProvider, (_, focus) {
      if (focus != null && focus.recipeId == recipe.id) showStep(focus.step);
    });

    // Both columns are on screen at expanded: no tab bar, the scaler and `⋯` in
    // the hero, the back-links under the ingredients column.
    final wide = AnsiLayout.of(context) == AnsiLayout.expanded;
    // The back-links tab exists only while something points here. A
    // still-loading query reads as no back-links.
    final usesAsync = ref.watch(recipeUsedInProvider(recipe.id));
    final uses = usesAsync.asData?.value ?? const <RecipeUse>[];
    // An errored query keeps the tab and says so inside it: "nothing points
    // here" and "could not find out" are different answers.
    final usesFailed = usesAsync.hasError;
    final tabs = [
      'Ingredients',
      'Method',
      if (usesFailed)
        'Used in'
      else if (uses.isNotEmpty)
        usedInTabLabel(uses.length),
    ];
    // The last back-link can go while the tab is open; fall back rather than
    // stare at a pane that no longer exists.
    final index = tab.value < tabs.length ? tab.value : 0;
    // Two session-held reading postures; see [ShowLineFigures] and
    // [CostReading].
    final lineFigures = ref.watch(showLineFiguresProvider);
    final costReading = ref.watch(costReadingProvider);
    // A planned arrival: the link names a week and that week still plans this
    // recipe. The page asks the week rather than trusting the parameter, since
    // a stale link can outlive the meal.
    final key = weekKey;
    final placement = key == null
        ? const (days: <int>[], edited: false)
        : ref.watch(weekRecipePlacementProvider(recipe.id, key));
    final plannedWeek = placement.days.isEmpty ? null : key;
    // Choosing from Add to plan, the week is the one being planned into,
    // whether or not it plans the recipe yet.
    final choosing = key != null && choosingDay != null;
    final choiceWeek = choosing ? key : plannedWeek;
    // What that week says about this recipe: its overrides and its own
    // re-summation (absent while the week varies nothing).
    final weekAnswers = choiceWeek == null
        ? null
        : ref.watch(weekOverridesForProvider(choiceWeek)).asData?.value;
    final overrides = weekAnswers?[recipe.id] ?? const <LineOverride>[];
    // Asked only once the week has answered: a tick drawn early would be the
    // wrong one to tap.
    final choices = weekAnswers == null
        ? null
        : optionalChoices([
            for (final group in recipe.groups) ...group.items,
          ], overrides);
    final picks = choosing
        ? ref.watch(optionalPicksProvider(key, recipe.id))
        : const <String, bool>{};
    final weekSummary = plannedWeek == null
        ? null
        : ref
              .watch(weekVariantMacrosForProvider(plannedWeek))
              .asData
              ?.value[recipe.id];
    // Cost figures layered the same way: the week's when it varies the recipe,
    // the Library's otherwise. Absent while the ledger loads.
    final weekCost = plannedWeek == null
        ? null
        : ref
              .watch(weekVariantCostsForProvider(plannedWeek))
              .asData
              ?.value[recipe.id];
    final cost =
        weekCost ?? ref.watch(recipeCostsProvider).asData?.value[recipe.id];

    // Hero, ingredients, method and back-links are built once here and placed
    // by the band.
    final hero = _Hero(
      recipe: recipe,
      // The band under the title: which days of the originating week cook this,
      // and whether the week varies it.
      band: choosing
          ? _ChoosingFor(
              days: {...placement.days, choosingDay!}.toList()..sort(),
            )
          : plannedWeek == null
          ? null
          : PlannedThisWeekBand(
              days: placement.days,
              edited: placement.edited,
              recipeId: recipe.id,
            ),
    );
    final edit = _EditDoor(
      recipe: recipe,
      plannedWeek: plannedWeek,
      days: placement.days,
      inHeader: !wide,
    );
    // Ansi sees this page: the recipe, the stepper's servings, the week it
    // was opened from and the steps struck off, read afresh per question.
    final ask = _AskDoor(
      recipe: recipe,
      plannedWeek: plannedWeek,
      struck: () => struck.value,
      inHeader: !wide,
    );
    final menu = _RecipeMenu(
      recipe: recipe,
      showLineFigures: lineFigures,
      // At expanded the ingredients are always on screen, so the toggle is
      // always about something visible.
      offerLineFigures: wide || index == 0,
      inHeader: !wide,
    );
    final scaler = _ScaleControl(
      recipe: recipe,
      count: servings,
      onChanged: setServings,
    );
    final ingredients = _IngredientsTab(
      recipe: recipe,
      servings: servings,
      onServings: setServings,
      showLineFigures: lineFigures,
      costReading: costReading,
      cost: cost,
      onReading: (wantCost) =>
          ref.read(costReadingProvider.notifier).show(cost: wantCost),
      // The scaler is in the hero at expanded, where it reaches both columns.
      // Choosing is one question: no scaler over it and no totals under it,
      // which could not yet count what is being picked.
      showScaler: !wide && !choosing,
      showPanel: !choosing,
      choices: choices,
      picks: picks,
      choosing: choosing,
      weekKey: choiceWeek,
      overrides: overrides,
      weekSummary: weekSummary,
    );
    final method = _MethodTab(
      recipe: recipe,
      servings: servings,
      struck: struck.value,
      onToggle: toggleStruck,
      stepKey: (i) => stepKeys.putIfAbsent(i, GlobalKey.new),
      // The lines this week does not cook, left out or never picked, so the
      // method never asks for what was not bought.
      weekExcluded: {
        for (final o in overrides)
          if (o.action == LineOverrideAction.exclude)
            if (o.recipeLineItemId != null) o.recipeLineItemId!,
        for (final choice in choices ?? const <OptionalChoice>[])
          if (!choice.includedWith(picks)) ...choice.lineIds,
      },
    );
    final backLinks = usesFailed
        ? AnsiErrorState(
            what: 'what this is used in',
            error: usesAsync.error!,
            stackTrace: usesAsync.stackTrace,
            onRetry: () => ref.invalidate(recipeUsedInProvider(recipe.id)),
          )
        : _UsedInList(uses: uses);

    return FScaffold(
      childPad: false,
      footer: !choosing
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ansiPageGutter,
                  10,
                  ansiPageGutter,
                  12,
                ),
                child: FButton(
                  onPress: () => ansiBack(context, home: '/week'),
                  child: const Text('Done'),
                ),
              ),
            ),
      header: FHeader.nested(
        prefixes: [
          FHeaderAction.back(
            // A cold deep link has no page beneath to pop. With `?week=` the
            // referring tab is the Week, read from the raw parameter whether or
            // not the meal is still planned.
            onPress: () =>
                ansiBack(context, home: weekKey == null ? '/' : '/week'),
          ),
        ],
        // At expanded the pencil and the menu hang in the hero beside the
        // scaler, which is where the width gives them room.
        suffixes: [
          if (!wide) ...[const _AwakeSun(inHeader: true), ask, edit, menu],
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          ansiPageGutter,
          4,
          ansiPageGutter,
          32,
        ),
        children: wide
            ? [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: hero),
                    const SizedBox(width: 20),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!choosing) ...[
                          SizedBox(width: _kScalerWidth, child: scaler),
                          const SizedBox(width: 12),
                        ],
                        const _AwakeSun(inHeader: false),
                        ask,
                        edit,
                        menu,
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const _Hairline(),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: _kIngredientsColumn,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _ColumnHeading('Ingredients'),
                          ingredients,
                          // The back-links close the ingredients column, only
                          // while something points here.
                          if (usesFailed || uses.isNotEmpty) ...[
                            const SizedBox(height: 26),
                            _ColumnHeading(
                              usesFailed
                                  ? 'Used in'
                                  : usedInTabLabel(uses.length),
                            ),
                            backLinks,
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [const _ColumnHeading('Method'), method],
                      ),
                    ),
                  ],
                ),
              ]
            : [
                hero,
                const SizedBox(height: 20),
                _TabBar(
                  labels: tabs,
                  index: index,
                  onChanged: (i) => tab.value = i,
                  // The Method tab's chips carry scaled numbers, so the tab bar
                  // says what they are scaled to. Same servings state as the
                  // scaler.
                  trailing: index != 1
                      ? null
                      : Text(
                          'for ${scaleWord(recipe, servings)}',
                          style: ansiMono(size: 11, color: AnsiColors.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                const SizedBox(height: 4),
                if (index == 0)
                  ingredients
                else if (index == 1)
                  method
                else
                  backLinks,
              ],
      ),
    );
  }
}

/// Who the choice is for, while choosing from *Add to plan*: `for Tuesday`,
/// or every day one tick answers for.
class _ChoosingFor extends ConsumerWidget {
  const _ChoosingFor({required this.days});

  final List<int> days;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Text(
    choosingForLine(days, ref.watch(weekShapeProvider)),
    style: ansiMono(size: 11, color: AnsiColors.muted),
  );
}

/// The ingredients column's fixed width at [AnsiLayout.expanded]; the method
/// column takes the rest.
const double _kIngredientsColumn = 340;

/// The scaler's width: enough for "12 servings" on one line.
const double _kScalerWidth = 300;

/// The page's top: book line, title, week band and chips. At expanded it also
/// holds the scaler, the pencil and the `⋯`.
class _Hero extends StatelessWidget {
  const _Hero({required this.recipe, this.band});

  final Recipe recipe;

  /// The planned-this-week line, between the title and the chips. Null from
  /// the Library, where there is no week to state.
  final Widget? band;

  @override
  Widget build(BuildContext context) {
    final title = recipe.title.isEmpty ? 'Untitled recipe' : recipe.title;
    final band = this.band;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_breadcrumb(recipe), style: ansiLabel(color: AnsiColors.herb)),
        const SizedBox(height: 8),
        Text(
          title,
          style: ansiSerif(size: AnsiType.display, weight: FontWeight.w700),
        ),
        if (band != null) ...[const SizedBox(height: 10), band],
        const SizedBox(height: 12),
        _Chips(recipe: recipe),
      ],
    );
  }

  /// The "BOOK · SECTION" eyebrow above the title (design board `.r-book`).
  /// Falls back to "RECIPE" when the recipe isn't filed yet.
  String _breadcrumb(Recipe recipe) {
    final crumbs = [recipe.bookName, recipe.sectionName]
        .where((s) => s != null && s.isNotEmpty)
        .map((s) => s!.toUpperCase())
        .join(' · ');
    return crumbs.isEmpty ? 'RECIPE' : crumbs;
  }
}

/// A column's name at [AnsiLayout.expanded] — the micro-label over a rule that
/// the tab bar's underline is doing on a phone.
class _ColumnHeading extends StatelessWidget {
  const _ColumnHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(label.toUpperCase(), style: ansiLabel()),
        ),
        const _Hairline(),
      ],
    );
  }
}

/// Keep screen on, while it holds: a sun beside the `⋯`, and the other way
/// off. Nothing while the screen may sleep.
class _AwakeSun extends ConsumerWidget {
  const _AwakeSun({required this.inHeader});

  /// Whether it is an [FHeaderAction], as the `⋯` is on a phone.
  final bool inHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(keepScreenOnProvider)) return const SizedBox.shrink();
    void off() => ref.read(keepScreenOnProvider.notifier).toggle();
    const sun = Icon(FLucideIcons.sun, color: AnsiColors.herb);
    return inHeader
        ? FHeaderAction(
            icon: sun,
            semanticsLabel: 'Let the screen sleep',
            onPress: off,
          )
        : AnsiTap(
            onTap: off,
            semanticsLabel: 'Let the screen sleep',
            padding: const EdgeInsets.all(6),
            child: const Icon(
              FLucideIcons.sun,
              size: 18,
              color: AnsiColors.herb,
            ),
          );
  }
}

/// Ask Ansi about this recipe: the sheet opens seeing the recipe at
/// the servings the stepper shows.
class _AskDoor extends StatelessWidget {
  const _AskDoor({
    required this.recipe,
    required this.plannedWeek,
    required this.struck,
    required this.inHeader,
  });

  final Recipe recipe;
  final String? plannedWeek;

  /// The struck method keys (`s2`, `s2:c0`), read when a question is asked.
  final Set<String> Function() struck;

  /// Whether it is an [FHeaderAction], as the `⋯` is on a phone.
  final bool inHeader;

  void _open(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    unawaited(
      showAskSheet(
        context,
        screen: () => AskRecipeScreen(
          recipeId: recipe.id,
          title: recipe.title,
          servings:
              container.read(recipeServingsProvider(recipe.id)) ??
              writtenCountOf(recipe),
          servingsBase: recipe.servingsBase,
          weekKey: plannedWeek,
          struckSteps: [
            for (final key in struck())
              if (RegExp(r'^s(\d+)$').firstMatch(key) case final m?)
                int.parse(m.group(1)!) + 1,
          ]..sort(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => inHeader
      ? FHeaderAction(
          icon: const Icon(FLucideIcons.messageCircleQuestion),
          semanticsLabel: 'Ask Ansi about this recipe',
          onPress: () => _open(context),
        )
      : AnsiTap(
          onTap: () => _open(context),
          semanticsLabel: 'Ask Ansi about this recipe',
          padding: const EdgeInsets.all(6),
          child: const Icon(FLucideIcons.messageCircleQuestion, size: 18),
        );
}

/// The page's pencil: the recipe's most-used verb, so it stands in the bar
/// rather than behind the `⋯`.
///
/// From the Library it opens the editor. From a week that plans the recipe it
/// asks which edit — the recipe everywhere, or what those days cook — so the
/// two doors stand together and read as two.
class _EditDoor extends ConsumerWidget {
  const _EditDoor({
    required this.recipe,
    required this.plannedWeek,
    required this.days,
    required this.inHeader,
  });

  final Recipe recipe;

  /// The week that plans this recipe, once checked against the week itself.
  /// Null from the Library, and then there is one edit and no question.
  final String? plannedWeek;

  /// Which days of that week cook it, for the week door's own label.
  final List<int> days;

  /// See [_RecipeMenu.inHeader].
  final bool inHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plannedWeek = this.plannedWeek;
    void editRecipe() => context.pushOnce('/recipes/${recipe.id}/edit');
    Widget pencil(VoidCallback onPress) => inHeader
        ? FHeaderAction(
            icon: const Icon(FLucideIcons.pencil),
            semanticsLabel: 'Edit recipe',
            onPress: onPress,
          )
        : AnsiTap(
            onTap: onPress,
            semanticsLabel: 'Edit recipe',
            color: AnsiColors.muted,
            padding: const EdgeInsets.all(6),
            child: const Icon(FLucideIcons.pencil, size: 18),
          );
    if (plannedWeek == null) return pencil(editRecipe);
    return FPopoverMenu(
      // `menuBuilder`, not `menu`: an item dismisses the menu before it
      // navigates.
      menuBuilder: (_, controller, _) => [
        FItemGroup(
          children: [
            FItem(
              prefix: const Icon(FLucideIcons.pencil),
              title: const Text('Edit recipe'),
              onPress: () {
                unawaited(controller.hide());
                editRecipe();
              },
            ),
            // It names the days it covers, because those are what it changes.
            FItem(
              prefix: const Icon(FLucideIcons.calendarCog),
              title: Text(
                editForThisWeekItem(
                  days,
                  ref.watch(weekShapeProvider).shortLabels,
                  weekKey: plannedWeek,
                ),
              ),
              onPress: () {
                unawaited(controller.hide());
                context.pushOnce(
                  '/recipes/${recipe.id}/edit?week=$plannedWeek',
                );
              },
            ),
          ],
        ),
      ],
      builder: (context, controller, _) => pencil(controller.toggle),
    );
  }
}

/// The page's `⋯`: the less-used verbs, grouped by what they touch — the
/// household's recipe (favourite, share), how this phone reads it (screen,
/// line figures), and Delete set apart. In the header on a phone, in the hero
/// at [AnsiLayout.expanded].
class _RecipeMenu extends ConsumerWidget {
  const _RecipeMenu({
    required this.recipe,
    required this.showLineFigures,
    required this.offerLineFigures,
    required this.inHeader,
  });

  final Recipe recipe;

  /// Whether the trigger is an [FHeaderAction], which asserts on an [FHeader]
  /// ancestor the hero does not have.
  final bool inHeader;

  /// Whether the lines are currently printing their own figures — the item
  /// says what the tap will do.
  final bool showLineFigures;

  /// Whether to offer that toggle at all: only where the lines it changes are
  /// on screen.
  final bool offerLineFigures;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The favorite flag lives on the list summary (the planner's Favorites
    // tab reads the same row), not the aggregate — resolve it from there.
    final favorite =
        ref
            .watch(recipeListProvider)
            .asData
            ?.value
            .where((r) => r.id == recipe.id)
            .firstOrNull
            ?.favorite ??
        false;
    final shareBase = ref.watch(shareBaseUrlProvider);
    final shared =
        shareBase.isNotEmpty &&
        (ref.watch(recipeSharedProvider(recipe.id)).value ?? false);
    return FPopoverMenu(
      // `menuBuilder`, not `menu`: an item has to be able to dismiss the
      // menu it was picked from before it navigates or opens a dialog.
      menuBuilder: (_, controller, _) => [
        // What the household holds: written, synced, seen by both.
        FItemGroup(
          children: [
            FItem(
              prefix: Icon(favorite ? FLucideIcons.starOff : FLucideIcons.star),
              title: Text(favorite ? 'Unfavorite' : 'Favorite'),
              onPress: () {
                unawaited(controller.hide());
                unawaited(
                  ref.write(
                    context,
                    favorite ? 'unfavourite it' : 'favourite it',
                    () => ref
                        .read(recipeRepositoryProvider)
                        .setFavorite(recipe.id, !favorite),
                  ),
                );
              },
            ),
            // A public, read-only link to the recipe as it is now. Offered
            // only by a build that knows where the page is served from.
            if (shareBase.isNotEmpty)
              FItem(
                prefix: const Icon(FLucideIcons.link),
                title: const Text('Share link'),
                onPress: () {
                  unawaited(controller.hide());
                  unawaited(
                    shareRecipeLink(
                      context,
                      recipeId: recipe.id,
                      title: recipe.title,
                      base: shareBase,
                    ),
                  );
                },
              ),
            // Only while a link stands, and only once the server has said so:
            // a page that could not ask offers sharing alone.
            if (shared)
              FItem(
                prefix: const Icon(FLucideIcons.unlink),
                title: const Text('Stop sharing'),
                onPress: () {
                  unawaited(controller.hide());
                  unawaited(stopSharingRecipe(context, recipeId: recipe.id));
                },
              ),
          ],
        ),
        // Reading postures: held for the session on this phone, written
        // nowhere. The always-present one leads, so the group's top does not
        // move between tabs.
        FItemGroup(
          children: [
            // Off, the phone sleeps as it would; a running timer still rings
            // through its notification.
            FItem(
              prefix: const Icon(FLucideIcons.sun),
              title: Text(
                ref.watch(keepScreenOnProvider)
                    ? 'Let the screen sleep'
                    : 'Keep screen on',
              ),
              onPress: () {
                unawaited(controller.hide());
                ref.read(keepScreenOnProvider.notifier).toggle();
              },
            ),
            // One item for both readings: the lines print whichever figures the
            // panel is reading.
            if (offerLineFigures)
              FItem(
                prefix: const Icon(FLucideIcons.sigma),
                title: Text(
                  showLineFigures ? 'Hide line figures' : 'Show line figures',
                ),
                onPress: () {
                  unawaited(controller.hide());
                  ref.read(showLineFiguresProvider.notifier).toggle();
                },
              ),
          ],
        ),
        FItemGroup(
          children: [
            FItem(
              variant: FItemVariant.destructive,
              prefix: const Icon(FLucideIcons.trash2),
              title: const Text('Delete'),
              onPress: () {
                unawaited(controller.hide());
                unawaited(_confirmDelete(context, ref, recipe));
              },
            ),
          ],
        ),
      ],
      builder: (context, controller, _) => inHeader
          ? FHeaderAction(
              icon: const Icon(FLucideIcons.ellipsis),
              semanticsLabel: 'More',
              onPress: controller.toggle,
            )
          // In the hero there is no header to be an action of, so the glyph
          // stands on its own, sized to the row it sits in.
          : AnsiTap(
              onTap: controller.toggle,
              semanticsLabel: 'More',
              color: AnsiColors.muted,
              padding: const EdgeInsets.all(6),
              child: const Icon(FLucideIcons.ellipsis, size: 18),
            ),
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  Recipe recipe,
) async {
  // A recipe something points at is not deleted, and the refusal names the
  // count. Read the keepAlive repository, not cached rows, so the answer is
  // true at the tap.
  //
  // Guarded: a check that threw must not read as "nothing points here". What
  // runs after an awaited dialog goes through the container and the host
  // (`hostContextOf`), never `ref`.
  final repository = ref.read(recipeRepositoryProvider);
  final container = ProviderScope.containerOf(context, listen: false);
  final host = hostContextOf(context);
  final uses = await container.write(
    host,
    'check what uses this recipe',
    () => repository.usedIn(recipe.id),
  );
  if (uses == null) return;
  if (uses.isNotEmpty) {
    await refuseAnsi(
      // The host outlives the row — see [hostContextOf].
      // ignore: use_build_context_synchronously
      host.context,
      title: 'Can’t delete this recipe',
      body: deleteRefusalText(
        recipes: uses.map((u) => u.recipeId).toSet().length,
        lines: uses.length,
      ),
    );
    return;
  }

  final ok = await askAnsi(
    // The host outlives the row — see [hostContextOf].
    // ignore: use_build_context_synchronously
    host.context,
    title: 'Delete recipe?',
    confirm: 'Delete',
    destructive: true,
  );
  if (ok) {
    final deleted = await container.writeOk(
      host,
      'delete that recipe',
      () => repository.deleteRecipe(recipe.id),
    );
    if (!deleted) return;
    // `go`, not a replacement: this page is pushed above the tab shell, so
    // `go('/')` lands on the Library branch, while `pushReplacement('/')` would
    // stack a second shell.
    if (context.mounted) context.go('/');
  }
}

/// A plain-text tab bar with an underline under the active tab (no filled
/// segmented pill), matching the design board.
class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.labels,
    required this.index,
    required this.onChanged,
    this.trailing,
  });

  /// Two tabs, or three while something points at this recipe.
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  /// A fact about the open tab at the far end of the bar (what the Method's
  /// chips are scaled to), or null.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            _TabButton(
              label: labels[i],
              selected: index == i,
              onTap: () => onChanged(i),
            ),
            const SizedBox(width: 28),
          ],
          if (trailing != null)
            Expanded(
              child: Padding(
                // The tab labels' own bottom padding, so the two sit on one
                // baseline rather than the bar's edge.
                padding: const EdgeInsets.only(bottom: 10),
                child: Align(alignment: Alignment.centerRight, child: trailing),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AnsiColors.ink : const Color(0x00000000),
              width: 2,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            label,
            style: ansiSans(
              size: 16,
              color: selected ? AnsiColors.ink : AnsiColors.muted,
              weight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

/// A tight 1px rule for the dense ingredient list (Forui's [FDivider] carries a
/// 16px vertical margin, too loose for the design board's ingredient rows).
class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: AnsiColors.line);
}

class _Chips extends StatelessWidget {
  const _Chips({required this.recipe});

  final Recipe recipe;

  @override
  Widget build(BuildContext context) {
    final keeps = recipe.keepsForDays;
    final freezer = recipe.freezerDays;
    final cook = recipe.cookTimeSeconds;
    final total = recipe.totalTimeSeconds;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (keeps != null) _Chip('keeps $keeps d', freshness: true),
        if (recipe.freezable)
          _Chip(freezer == null ? 'freezable' : 'freezable · $freezer d'),
        if (recipe.servingsBase case final serves?)
          _Chip('serves ${formatQuantity(serves)}'),
        // What one batch makes; a second pill when the yield states two
        // denominations. Independent of serves, which a recipe may not say.
        for (final label in yieldPillLabels(recipe.yields)) _Chip(label),
        // The printed times, each only when the page (or a human) stated it —
        // never a derived or invented one.
        if (cook != null) _Chip('cook ${formatDuration(cook)}'),
        if (total != null) _Chip('${formatDuration(total)} total'),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {this.freshness = false});

  final String text;

  /// When set, prefixes the freshness-scale signature bar (fresh → gone).
  final bool freshness;

  @override
  Widget build(BuildContext context) {
    return FBadge(
      variant: FBadgeVariant.secondary,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (freshness) ...[const FreshnessBar(), const SizedBox(width: 8)],
          Text(text, style: ansiMono(size: 11, color: AnsiColors.herbDeep)),
        ],
      ),
    );
  }
}

/// The "Used in · N" back-links: one row per referencing line (the parent
/// recipe, what its line asks for, and that as a share of a batch), each
/// pushing the parent. An amount that does not resolve says why.
class _UsedInList extends StatelessWidget {
  const _UsedInList({required this.uses});

  final List<RecipeUse> uses;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        for (final use in uses)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.pushOnce('/recipes/${use.recipeId}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  const Icon(kSubRecipeIcon, size: 15, color: AnsiColors.herb),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          use.title,
                          style: ansiSans(size: 15, weight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          usedInAmountLine(
                            quantity: use.quantity,
                            unit: use.unit,
                            amount: use.amount,
                            measureLabel: use.measureLabel,
                          ),
                          style: ansiMono(size: 10.5, color: AnsiColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    FLucideIcons.chevronRight,
                    size: 14,
                    color: AnsiColors.muted,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _IngredientsTab extends ConsumerWidget {
  const _IngredientsTab({
    required this.recipe,
    required this.servings,
    required this.onServings,
    required this.showLineFigures,
    required this.costReading,
    required this.cost,
    required this.onReading,
    required this.showScaler,
    required this.showPanel,
    required this.choices,
    required this.picks,
    required this.choosing,
    required this.weekKey,
    required this.overrides,
    required this.weekSummary,
  });

  final Recipe recipe;

  /// Servings, or batches when [recipe] does not say what it serves.
  final double servings;
  final ValueChanged<double> onServings;

  /// Whether each line prints its own figures under its name (the `⋯`
  /// toggle). WHICH figures is [costReading]'s answer.
  final bool showLineFigures;

  /// Whether the panel — and therefore the lines — reads COST rather than
  /// macros.
  final bool costReading;

  /// The recipe's honest cost, or null while the ledger is loading.
  final RecipeCostSummary? cost;

  /// Flips the panel's reading; the argument is what it is to BECOME.
  final ValueChanged<bool> onReading;

  /// Whether the servings scaler opens the list. False at
  /// [AnsiLayout.expanded], where it sits in the hero.
  final bool showScaler;

  /// Whether the totals close the list.
  final bool showPanel;

  /// The recipe's optional ingredients as the week answers them. Null from the
  /// Library, and until the week has answered: the tag is then a fact.
  final List<OptionalChoice>? choices;

  /// Picks made here and not yet written, while [choosing].
  final Map<String, bool> picks;

  /// Whether the ticks are *Add to plan*'s, written with Add.
  final bool choosing;

  /// The week that owns the page. Null from the Library.
  final String? weekKey;

  /// That week's deltas for this recipe, in stored order. Empty from the
  /// Library.
  final List<LineOverride> overrides;

  /// The week's own re-summation of the recipe, or null when the week varies
  /// nothing about it — the Library's figure is then exactly right.
  final RecipeMacroSummary? weekSummary;

  /// Opens the fix a named line's reason implies.
  ///
  /// An ingredient problem (stub, unknown row, missing density or piece weight)
  /// opens the ingredient's form; the nested reasons open the sub-recipe; a
  /// missing amount routes to the editor, since this page is read-only.
  void _fix(BuildContext context, MacroLineNote note) {
    final line = _lineById(recipe)[note.lineId];
    switch (note.reason) {
      case MacroLineReason.stubIngredient:
      case MacroLineReason.unknownIngredient:
      case MacroLineReason.needsDensity:
      case MacroLineReason.needsWeight:
        final id = line?.ingredientId;
        // Lands on the editing posture: the marker names a field to fill.
        if (id != null) context.pushOnce(ingredientDetailRoute(id, edit: true));
      case MacroLineReason.subRecipeUnresolved:
      case MacroLineReason.subRecipeIncomplete:
        final id = line?.subRecipeId;
        if (id != null) context.pushOnce('/recipes/$id');
      case MacroLineReason.noAmount:
      // A retired row's fix is not on the row — the row is gone. It is the
      // LINE, so the door is the editor, where the identity cell picks again.
      case MacroLineReason.removedIngredient:
        context.pushOnce('/recipes/${recipe.id}/edit');
      case MacroLineReason.imprecise:
      case MacroLineReason.optional:
        break; // excluded by rule — there is nothing to fix
    }
  }

  /// The muted second line under a row when the toggle is on: the row's macros
  /// at the amount shown, or the reason there are none.
  ///
  /// Figures are the summation's per-line record scaled by the page's factor,
  /// so nothing is converted twice. A folded multi-use row prints the sum of
  /// the uses that joined, passing over a use out by rule (a handful, an
  /// optional line), which the total passes over too; a use the total is
  /// waiting on leaves the row no figure. [marked] and optional rows say
  /// nothing here; they already say it elsewhere.
  ({Macros? figures, String? note}) _macroLine(
    LineUses uses,
    RecipeMacroSummary summary,
    double factor, {
    required bool marked,
  }) {
    const nothing = (figures: null, note: null);
    if (!showLineFigures || costReading) return nothing;
    // `fiber: 0` is the additive identity, so folding one use does not strip
    // the fibre a row does state ([Macros.fiber]).
    var total = const Macros(kcal: 0, protein: 0, carb: 0, fat: 0, fiber: 0);
    var joined = false;
    for (final use in uses.uses) {
      final contribution = summary.lineMacros[use.id];
      if (contribution == null) {
        if (marked) return nothing;
        final reason = summary.notes
            .where((n) => n.lineId == use.id)
            .firstOrNull
            ?.reason;
        if (reason == null) return nothing;
        // Out by rule, with nothing to fix: passed over, as the total does.
        if (byRuleReasons.contains(reason)) continue;
        return (figures: null, note: incompleteLineNote(reason));
      }
      total += contribution;
      joined = true;
    }
    return joined ? (figures: total.scaledBy(factor), note: null) : nothing;
  }

  /// The second line when the panel is reading cost: what the row comes to at
  /// the amount shown, the unit price, and where and when, or the reason
  /// the row was left out. Scaled from the summation's per-line record, and
  /// folded like [_macroLine].
  String? _costLine(LineUses uses, double factor) {
    final summary = cost;
    if (!showLineFigures || !costReading || summary == null) return null;
    var total = 0.0;
    var joined = false;
    UnitPrice? price;
    for (final use in uses.uses) {
      final contribution = summary.lineCosts[use.id];
      if (contribution == null) {
        // A use out by rule (`notCounted`) has nothing to fix: passed over,
        // as the total does.
        if (summary.notCounted.any((n) => n.lineId == use.id)) continue;
        final reason = summary.unpriced
            .where((n) => n.lineId == use.id)
            .firstOrNull
            ?.reason;
        return reason == null ? null : costLineNote(reason);
      }
      total += contribution.cents;
      joined = true;
      price ??= contribution.price;
    }
    if (!joined) return null;
    return lineCostText(
      CostLine(cents: total, price: price),
      factor: factor,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final factor = scaleFactorFor(recipe, servings);
    final summary = weekSummary ?? recipe.macros ?? const RecipeMacroSummary();
    // The panel's names and the rows' markers come from ONE list, keyed by
    // line id — one lookup, never a second computation that could disagree.
    final markers = {
      for (final note in fixableNotes(summary))
        if (note.lineId != null) note.lineId!: note,
    };
    final lines = [for (final group in recipe.groups) ...group.items];
    // The week's answer per line: struck where left out, the week's values
    // where stated, additions at the end.
    final entries = {
      for (final entry in draftLines(lines, overrides)) entry.line.id: entry,
    };
    final included = {
      for (final o in overrides)
        if (o.action == LineOverrideAction.include)
          if (o.recipeLineItemId != null) o.recipeLineItemId!,
    };
    final added = [
      for (final entry in entries.values)
        if (entry.added) scaleLineItem(entry.line, factor),
    ];

    final basis = recipe.figureBasis;
    final toggle = FiguresToggle(
      cost: costReading,
      onChanged: onReading,
      basis: basis,
    );

    Widget line(({LineUses uses, bool excluded}) row) => _line(
      context,
      ref,
      row: row,
      summary: summary,
      markers: markers,
      factor: factor,
    );
    // Where a week owns the page an optional line is asked about in place: an
    // ordinary row in its own group and order, its pill the switch.
    final asked = choices;
    final choiceOf = <String, OptionalChoice>{
      for (final choice in asked ?? const <OptionalChoice>[])
        for (final use in choice.uses.uses) use.id: choice,
    };
    // Opened to choose, the optional rows bring themselves on screen: the
    // last into view, then the first kept from leaving the top.
    String? firstAsked;
    String? lastAsked;
    if (choosing) {
      for (final group in recipe.groups) {
        for (final own in groupLineUses([
          for (final item in group.items)
            if (item.optional) item,
        ])) {
          if (!choiceOf.containsKey(own.uses.first.id)) continue;
          firstAsked ??= own.uses.first.id;
          lastAsked = own.uses.first.id;
        }
      }
    }
    List<Widget> rowsOf(List<LineItem> items) {
      final at = {for (final (i, item) in items.indexed) item.id: i};
      final placed = <(int, Widget)>[
        for (final row in _weekRows(
          [
            for (final item in items)
              if (asked == null || !item.optional) item,
          ],
          entries,
          factor,
        ))
          (at[row.uses.uses.first.id] ?? items.length, line(row)),
      ];
      if (asked != null) {
        for (final own in groupLineUses([
          for (final item in items)
            if (item.optional) item,
        ])) {
          final choice = choiceOf[own.uses.first.id];
          if (choice == null) continue;
          Widget row = KeyedSubtree(
            key: optionalRowKey(own.uses.first.id),
            child: _optionalRow(
              context,
              ref,
              choice: choice,
              own: own,
              summary: summary,
              markers: markers,
              factor: factor,
            ),
          );
          final id = own.uses.first.id;
          if (id == firstAsked || id == lastAsked) {
            row = OptionalReveal(
              start: id == firstAsked,
              end: id == lastAsked,
              child: row,
            );
          }
          placed.add((at[own.uses.first.id]!, row));
        }
      }
      placed.sort((a, b) => a.$1.compareTo(b.$1));
      return [for (final (_, row) in placed) row];
    }

    final inList = [
      for (final group in recipe.groups)
        (name: group.name, rows: rowsOf(group.items)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showScaler) ...[
          const SizedBox(height: 16),
          // A stretched stepper would spread its slack between the buttons, so
          // it is capped at the hero's width.
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _kScalerWidth),
              child: _ScaleControl(
                recipe: recipe,
                count: servings,
                onChanged: onServings,
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
        for (final group in inList) ...[
          if (group.name != null && group.rows.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 8),
              child: Text(
                // The stored name verbatim — authors write the full heading
                // ("for the curry", design board), so no prefix is added here.
                group.name!,
                style: ansiSerif(
                  size: AnsiType.row,
                  color: AnsiColors.herbDeep,
                  weight: FontWeight.w400,
                ).copyWith(fontStyle: FontStyle.italic),
              ),
            ),
            const _Hairline(),
          ],
          ...group.rows,
        ],
        // An override carries no group, so an added line has none to land in:
        // it sits after the last one, exactly where week mode puts it.
        for (final uses in groupLineUses(added))
          line((uses: uses, excluded: false)),
        // Below the list and clear of the scaler: the figure is per one basis,
        // not driven by the stepper.
        const SizedBox(height: 22),
        // One strip, two readings of the same lines (ADR-0017).
        if (!showPanel)
          const SizedBox.shrink()
        else if (costReading)
          RecipeCostPanel(summary: cost, header: toggle, basis: basis)
        else
          RecipeMacroPanel(
            summary: weekSummary ?? recipe.macros,
            header: toggle,
            basis: basis,
            onFix: (note) => _fix(context, note),
            includedNames: [
              for (final item in lines)
                if (included.contains(item.id))
                  item.subRecipe?.title ?? item.ingredientName,
            ],
            // The week's summation drops optional lines before it runs, so only
            // the Library's summary can name them.
            optionalNames: weekSummary == null
                ? const []
                : droppedNames(
                    effectiveLines(lines, overrides: overrides),
                    LineDropReason.optional,
                  ),
          ),
      ],
    );
  }

  /// One optional row as the week answers it: [own] is this group's use of
  /// [choice], at the week's amounts where it states them. In, it reads and
  /// counts like any line; out, it greys and has no figures. Its pill answers
  /// for every line of the ingredient, in every group.
  Widget _optionalRow(
    BuildContext context,
    WidgetRef ref, {
    required OptionalChoice choice,
    required LineUses own,
    required RecipeMacroSummary summary,
    required Map<String, MacroLineNote> markers,
    required double factor,
  }) {
    final ids = {for (final u in own.uses) u.id};
    final uses = LineUses(
      ingredientId: own.ingredientId,
      subRecipeId: own.subRecipeId,
      uses: [
        for (final u in choice.uses.uses)
          if (ids.contains(u.id)) scaleLineItem(u, factor),
      ],
    );
    final included = choice.includedWith(picks);
    // Out, it is in no total, so it has no figures and waits on nothing.
    final counted = included && showPanel;
    final note = counted ? _firstNote(uses, markers) : null;
    final macros = counted
        ? _macroLine(uses, summary, factor, marked: note != null)
        : const (figures: null, note: null);
    final saidInPlace = note?.reason == MacroLineReason.removedIngredient;
    return RecipeIngredientLine(
      uses: uses,
      scaled: factor != 1,
      picked: included,
      onPick: choice.lineIds.isEmpty
          ? null
          : () => _pick(context, ref, choice.lineIds, included: !included),
      quotes: stepUsesOf(
        recipe.methodSteps ?? const [],
        ids,
        lineById: _lineById(recipe),
      ),
      onOpenSubRecipe: (id) => _openSubRecipe(context, id),
      onOpenIngredient: (id) => context.pushOnce(ingredientDetailRoute(id)),
      macroMarker: note == null || saidInPlace
          ? null
          : incompleteLineNote(note.reason),
      macroLine: macros.figures,
      macroLineNote: macros.note ?? (counted ? _costLine(uses, factor) : null),
      onFixMacro: note == null || saidInPlace
          ? null
          : () => _fix(context, note),
    );
  }

  /// Answers for every line of one ingredient: into the Add sheet's picks
  /// while choosing, and as the write otherwise.
  void _pick(
    BuildContext context,
    WidgetRef ref,
    List<String> lineIds, {
    required bool included,
  }) {
    final key = weekKey;
    if (key == null) return;
    if (choosing) {
      ref
          .read(optionalPicksProvider(key, recipe.id).notifier)
          .pick(lineIds, included: included);
      return;
    }
    final week = weekStartOfKey(key, ref.read(weekShapeProvider));
    if (week == null) return;
    final repository = ref.read(weekVariantRepositoryProvider);
    unawaited(
      ref.write(
        context,
        included ? 'include it this week' : 'leave it out this week',
        () async {
          for (final id in lineIds) {
            await repository.setLineIncluded(
              week,
              recipe.id,
              id,
              included: included,
            );
          }
        },
      ),
    );
  }

  /// A sub-recipe's page, in the week that cooks it through this one: its own
  /// optional ingredients are picked there. While choosing, the meal that
  /// would cook it does not exist yet.
  void _openSubRecipe(BuildContext context, String id) =>
      context.pushOnce(recipePageRoute(id, weekKey: choosing ? null : weekKey));

  /// One display row with the week's answer on it: its doors and its figures.
  Widget _line(
    BuildContext context,
    WidgetRef ref, {
    required ({LineUses uses, bool excluded}) row,
    required RecipeMacroSummary summary,
    required Map<String, MacroLineNote> markers,
    required double factor,
  }) {
    final uses = row.uses;
    // A line this week does not cook is in no total, so it is waiting on
    // nothing and contributes nothing: it says one thing, that it is out.
    final note = row.excluded ? null : _firstNote(uses, markers);
    final macros = row.excluded
        ? const (figures: null, note: null)
        : _macroLine(uses, summary, factor, marked: note != null);
    // Under Cost the line says what it costs, the price behind it and where
    // that price came from — or, in the strip's own words, why it has none.
    final costNote = row.excluded ? null : _costLine(uses, factor);
    // The identity cell already says `ingredient removed · pick again`, so the
    // amount column does not repeat it.
    final saidInPlace = note?.reason == MacroLineReason.removedIngredient;
    return RecipeIngredientLine(
      uses: uses,
      scaled: factor != 1,
      struck: row.excluded,
      // A component's chip opens its target's page and an ingredient's name
      // opens its own. A struck line has neither.
      onOpenSubRecipe: row.excluded
          ? null
          : (id) => _openSubRecipe(context, id),
      onOpenIngredient: row.excluded
          ? null
          : (id) => context.pushOnce(ingredientDetailRoute(id)),
      macroMarker: note == null || saidInPlace
          ? null
          : incompleteLineNote(note.reason),
      macroLine: macros.figures,
      macroLineNote: macros.note ?? costNote,
      onFixMacro: note == null || saidInPlace
          ? null
          : () => _fix(context, note),
    );
  }
}

/// One group's rows in stored order as this week cooks them, scaled and folded
/// by identity. A line the week leaves out never joins a row that is still
/// cooked.
List<({LineUses uses, bool excluded})> _weekRows(
  List<LineItem> items,
  Map<String, WeekDraftLine> entries,
  double factor,
) {
  final drawn = <String, ({LineItem line, bool excluded})>{};
  for (final item in items) {
    final entry = entries[item.id];
    // A line the recipe lost while the page was open (the other phone's edit,
    // arriving mid-read) is simply not drawn.
    if (entry == null) continue;
    drawn[item.id] = (
      line: scaleLineItem(entry.line, factor),
      excluded: entry.excluded,
    );
  }
  final folded = {
    for (final uses in groupLineUses([
      for (final item in items)
        if (drawn[item.id] case (line: final line, excluded: false)) line,
    ]))
      uses.uses.first.id: uses,
  };
  final rows = <({LineUses uses, bool excluded})>[];
  for (final item in items) {
    final row = drawn[item.id];
    if (row == null) continue;
    if (row.excluded) {
      rows.add((
        uses: LineUses(
          ingredientId: row.line.ingredientId,
          subRecipeId: row.line.subRecipeId,
          uses: [row.line],
        ),
        excluded: true,
      ));
    } else {
      // Every folded row is emitted once, at its first use.
      final uses = folded[item.id];
      if (uses != null) rows.add((uses: uses, excluded: false));
    }
  }
  return rows;
}

/// The recipe's line items by id, for resolving a macro note's `lineId`. Read
/// off the unscaled recipe; scaling keeps ids.
Map<String, LineItem> _lineById(Recipe recipe) => {
  for (final group in recipe.groups)
    for (final item in group.items) item.id: item,
};

/// The first note that names any of a display row's sibling lines.
MacroLineNote? _firstNote(LineUses uses, Map<String, MacroLineNote> markers) {
  for (final use in uses.uses) {
    final note = markers[use.id];
    if (note != null) return note;
  }
  return null;
}

/// `Scale to  −  1¾ servings  +`, or `2 batches` for a recipe that says no
/// servings. A part steps to the whole either side of it (`1¾` reads `1` or
/// `2`), a whole by one, never below one. The figure itself is a door: tapped,
/// it becomes a field that takes any amount (`1 3/4`, `2.5`; in batches also an
/// amount of what one makes, `160 g`), kept on submit or when the field lets
/// go.
class _ScaleControl extends HookWidget {
  const _ScaleControl({
    required this.recipe,
    required this.count,
    required this.onChanged,
  });

  final Recipe recipe;

  /// Servings, or batches when [recipe] does not say what it serves.
  final double count;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final typing = useState(false);
    final focus = useFocusNode();
    final controller = useTextEditingController();
    void keep() {
      if (!typing.value) return;
      typing.value = false;
      final typed = recipe.servingsBase == null
          ? batchesFromText(controller.text, recipe.yields)
          : servingsFromText(controller.text);
      if (typed != null && typed != count) onChanged(typed);
    }

    useEffect(() {
      void left() {
        if (!focus.hasFocus) keep();
      }

      focus.addListener(left);
      return () => focus.removeListener(left);
    }, [focus]);

    final down = wholeBelow(count);
    final noun = recipe.servingsBase == null ? 'batches' : 'servings';
    // The count alone: a factor beside them (`·0.44×`) is the scaling's
    // arithmetic, not a number a cook acts on.
    final said = Text(
      scaleWord(recipe, count),
      textAlign: TextAlign.center,
      style: ansiSans(size: 17, weight: FontWeight.w700),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AnsiColors.paper,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: AnsiStepperRow(
          small: true,
          leading: Expanded(
            child: Text(
              'Scale\nto',
              style: ansiSans(size: 13, color: AnsiColors.muted),
            ),
          ),
          onDecrement: down >= 1 ? () => onChanged(down) : null,
          onIncrement: () => onChanged(wholeAbove(count)),
          value: Expanded(
            flex: 3,
            child: typing.value
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: FTextField(
                      key: const ValueKey('scale-servings-field'),
                      autofocus: true,
                      focusNode: focus,
                      // A text keyboard: iOS's numeric pads have no `/`, so
                      // `1 3/4` could not be typed.
                      keyboardType: TextInputType.text,
                      textAlign: TextAlign.center,
                      control: FTextFieldControl.managed(
                        controller: controller,
                      ),
                      onSubmit: (_) => keep(),
                    ),
                  )
                : Semantics(
                    button: true,
                    label: '${formatQuantity(count)} $noun, type an amount',
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        key: const ValueKey('scale-servings'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          controller.text = formatQuantity(count);
                          controller.selection = TextSelection(
                            baseOffset: 0,
                            extentOffset: controller.text.length,
                          );
                          typing.value = true;
                        },
                        child: said,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The method, with the cook's ticks and timers on it.
///
/// Tapping a chip strikes it; tapping the row strikes the prose and every chip
/// in it, because a text decoration does not cross into widget spans.
/// Un-striking a step leaves each chip as it was. Keys are positional: `s2` for
/// the step, `s2:c0` for its nth chip.
///
/// A timer chip is never struck: its tap starts the timer at the middle of its
/// range, and once held opens its sheet. Watching the timers here, not in the
/// page, keeps the once-a-second count from rebuilding the ingredients.
class _MethodTab extends ConsumerWidget {
  const _MethodTab({
    required this.recipe,
    required this.servings,
    this.struck = const {},
    this.onToggle,
    this.weekExcluded = const {},
    this.stepKey,
  });

  final Recipe recipe;

  /// Servings, or batches when [recipe] does not say what it serves.
  final double servings;

  /// The struck keys, in the shape the class doc describes.
  final Set<String> struck;

  /// Toggles one of those keys. Null renders the method read-only.
  final ValueChanged<String>? onToggle;

  /// Line ids this week leaves out — muted in the method, never ruled through.
  final Set<String> weekExcluded;

  /// The key a step is found by when a timer asks the page to show it.
  final GlobalKey Function(int index)? stepKey;

  /// The chip ordinals struck within step [index].
  Set<int> _struckChips(int index) {
    final prefix = 's$index:c';
    return {
      for (final key in struck)
        if (key.startsWith(prefix)) int.parse(key.substring(prefix.length)),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokenized = recipe.methodSteps;
    final plain = recipe.steps;
    if ((tokenized == null || tokenized.isEmpty) && plain.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'No method written yet.',
          style: ansiMono(size: 12, color: AnsiColors.muted),
        ),
      );
    }

    // A tokenized (imported) method renders chips via the fold; the chips'
    // numbers come live off the line items, scaled with the servings control.
    if (tokenized != null && tokenized.isNotEmpty) {
      final lineById = {
        for (final g in recipe.groups)
          for (final i in g.items) i.id: i,
      };
      final factor = scaleFactorFor(recipe, servings);
      final timers = ref.watch(cookTimersProvider);
      final title = recipe.title.isEmpty ? 'Untitled recipe' : recipe.title;
      void onTimer(int step, int ordinal, MethodTimerSpan span) {
        final id = timerIdFor(recipe.id, step, ordinal);
        if (timers[id] != null) {
          unawaited(showTimerSheet(context, id));
          return;
        }
        ref
            .read(cookTimersProvider.notifier)
            .start(
              recipeId: recipe.id,
              recipeTitle: title,
              step: step,
              ordinal: ordinal,
              lowSeconds: span.lowSeconds,
              highSeconds: span.highSeconds,
            );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          for (var i = 0; i < tokenized.length; i++) ...[
            if (i > 0) const FDivider(),
            _StepRow(
              key: stepKey?.call(i),
              number: i + 1,
              struck: struck.contains('s$i'),
              onToggle: onToggle == null ? null : () => onToggle!('s$i'),
              child: MethodStepText(
                step: tokenized[i],
                lineById: lineById,
                factor: factor,
                stepStruck: struck.contains('s$i'),
                struckChips: onToggle == null ? null : _struckChips(i),
                onToggleChip: onToggle == null
                    ? null
                    : (chip) => onToggle!('s$i:c$chip'),
                weekExcluded: weekExcluded,
                timerAt: (ordinal) => timers[timerIdFor(recipe.id, i, ordinal)],
                now: timers.now,
                onTimer: (ordinal, span) => onTimer(i, ordinal, span),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        for (var i = 0; i < plain.length; i++) ...[
          if (i > 0) const FDivider(),
          _StepRow(
            number: i + 1,
            struck: struck.contains('s$i'),
            onToggle: onToggle == null ? null : () => onToggle!('s$i'),
            child: Text(
              plain[i],
              style: struck.contains('s$i')
                  ? ansiSans(
                      size: 16,
                      height: 1.4,
                      color: AnsiColors.muted,
                    ).copyWith(decoration: TextDecoration.lineThrough)
                  : ansiSans(size: 16, height: 1.4),
            ),
          ),
        ],
      ],
    );
  }
}

/// One step: a mono digit in its own column, then the step. With [onToggle] the
/// whole row is the tap target; chips keep their own taps because a child is
/// hit-tested first.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.child,
    this.struck = false,
    this.onToggle,
    super.key,
  });

  final int number;
  final Widget child;
  final bool struck;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 26,
            child: Padding(
              // Sits the digit on the first line of the prose beside it.
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$number',
                style: ansiMono(
                  size: 13,
                  color: struck ? AnsiColors.muted : AnsiColors.herb,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(child: child),
        ],
      ),
    );
    final onToggle = this.onToggle;
    if (onToggle == null) return row;
    return FTappable(
      onPress: onToggle,
      semanticsLabel: 'step $number',
      behavior: HitTestBehavior.opaque,
      child: row,
    );
  }
}
