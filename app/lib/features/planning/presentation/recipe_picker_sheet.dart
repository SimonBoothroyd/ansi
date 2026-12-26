/// The meal picker: the shared picker shell over the household's recipes
/// (Recent · Books · Favorites), with "already this week" quick picks and
/// per-serving macros or an `incomplete` badge on each row.
///
/// Search is the shared [searchRank] rule over titles. Once something is typed,
/// an `INGREDIENTS` section follows the recipes; when nothing matches, the
/// footer offers to plan the typed words as a meal eaten out. Resolves to a
/// [PickedMeal], or null if dismissed.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/search/search_rank.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/dashed_border_box.dart';
import '../../../shared/freshness_bar.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/incomplete_macros.dart';
import '../../../shared/picker_shell.dart';
import '../../account/data/household_providers.dart';
import '../../books/domain/book.dart';
import '../../books/domain/library_search.dart';
import '../../books/presentation/book_view_models.dart';
import '../../cook_plan/domain/leftovers.dart';
import '../../cook_plan/presentation/leftovers_view_models.dart'
    show leftoversGoodOnProvider;
import '../../ingredients/domain/ingredient.dart';
import '../../ingredients/presentation/ingredient_picker.dart'
    show IngredientRow, useIngredientSearch;
import '../../ingredients/presentation/macros_format.dart';
import '../../recipes/domain/figure_basis.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/presentation/component_format.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import '../domain/planning.dart';
import '../domain/use_up.dart';
import 'use_up_block.dart';
import 'use_up_view_models.dart';
import 'week_format.dart';
import 'week_view_models.dart';
import 'week_widgets.dart';
import 'whats_left_sheet.dart';

/// What the picker resolved to: a recipe, a bare ingredient, or a meal out.
sealed class PickedMeal {
  const PickedMeal();
}

final class PickedRecipe extends PickedMeal {
  const PickedRecipe(this.recipe);

  final RecipeSummary recipe;
}

final class PickedIngredientMeal extends PickedMeal {
  const PickedIngredientMeal(this.ingredient);

  final Ingredient ingredient;
}

/// A fridge or freezer row, eaten rather than cooked: offered first, in *Use
/// up*, while it is good for the day.
final class PickedLeftover extends PickedMeal {
  const PickedLeftover(this.leftover, this.recipe);

  final Leftover leftover;

  /// The recipe it is a batch of, for the confirm sheet's card.
  final RecipeSummary recipe;
}

/// A meal eaten out. Offered only when the typed words match no recipe and no
/// ingredient — or, for what was had instead, whenever something is typed.
final class PickedMealOut extends PickedMeal {
  const PickedMealOut(this.label);

  /// What was typed, trimmed. Nothing is minted for it in the Library or the
  /// vocabulary.
  final String label;
}

/// Opens the meal picker for a meal on [dayOfWeek] in [slot]. Resolves to the
/// pick, or null if dismissed.
///
/// [instead] is for what someone had instead of a planned meal: whatever is
/// typed can always be noted as it is, since a lunch out rarely matches
/// nothing in the whole vocabulary, and there is no new recipe to build.
///
/// With [weekStart] — planning, not *Had instead* — the fridge rows still good
/// on that day and the freezer rows lead the list, in *Leftovers*.
Future<PickedMeal?> showRecipePickerSheet(
  BuildContext context, {
  required int dayOfWeek,
  required String slot,
  bool instead = false,
  DateTime? weekStart,
}) {
  return showAnsiSheet<PickedMeal>(
    context: context,
    builder: (_) => _RecipePickerSheet(
      dayOfWeek: dayOfWeek,
      slot: slot,
      instead: instead,
      weekStart: weekStart,
    ),
  );
}

class _RecipePickerSheet extends HookConsumerWidget {
  const _RecipePickerSheet({
    required this.dayOfWeek,
    required this.slot,
    required this.instead,
    required this.weekStart,
  });

  final int dayOfWeek;
  final String slot;
  final bool instead;
  final DateTime? weekStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = useState('');
    final tab = useState(0); // 0 = Recent, 1 = Books, 2 = Favorites
    // The same vocabulary search the ingredient pickers run.
    final ingredientSearch = useIngredientSearch(ref, context);

    // These only decorate the rows (filing, avatars, "last planned"); a missing
    // one is a quieter row.
    final recipes = ref.watch(recipeListProvider).asData?.value ?? const [];
    final library = ref.watch(libraryProvider).asData?.value ?? const [];
    final week = ref.watch(viewedWeekProvider).asData?.value;
    final members = ref.watch(membersProvider).asData?.value ?? const [];
    final lastPlanned =
        ref.watch(lastPlannedByRecipeProvider).asData?.value ??
        const <String, DateTime>{};
    final filing = filingByRecipe(library);

    // The shared title search, as in the editor's "Your recipes" section. An
    // empty query matches everything. Only the best tier is shown: guesses
    // appear only when no title was spelled right.
    final tier = bestTier([
      for (final r in recipes) recipeTitleHit(r.title, query.value),
    ]);

    // What was typed, trimmed.
    final typed = query.value.trim();
    bool matches(String title) {
      if (query.value.isEmpty) return true;
      final hit = recipeTitleHit(title, query.value);
      return hit != null && hit.tier == tier;
    }

    final guessing = tier == SearchTier.typo;

    // Distinct recipes already planned this week, with every day each is
    // planned on, in day order.
    final alreadyThisWeek = <String, ({String title, List<int> days})>{};
    for (final e in week?.entries ?? const <PlanEntry>[]) {
      // Recipe quick picks only; other kinds are skipped by kind, not by a null
      // title.
      if (e.kind != PlanEntryKind.recipe) continue;
      if (e.recipeTitle == null) continue;
      final days = (alreadyThisWeek[e.recipeId!] ??= (
        title: e.recipeTitle!,
        days: <int>[],
      )).days;
      if (!days.contains(e.dayOfWeek)) days.add(e.dayOfWeek);
    }
    for (final dish in alreadyThisWeek.values) {
      dish.days.sort();
    }

    // What the fridge and the freezer hold that this day can still eat.
    final start = weekStart;
    final leftovers = start == null || instead
        ? const <Leftover>[]
        : ref.watch(
            leftoversGoodOnProvider(
              DateTime(start.year, start.month, start.day + dayOfWeek),
            ),
          );

    // And the recipes that would use the most of last week's spare food.
    final useUp = start == null || instead
        ? null
        : ref.watch(useUpProvider(start)).asData?.value;
    final offered = useUp?.offered ?? const <UseUpSuggestion>[];

    void pick(RecipeSummary r) => Navigator.of(context).pop(PickedRecipe(r));

    Widget row(RecipeSummary r, {Filing? explicitFiling}) => _RecipeRow(
      recipe: r,
      filing: explicitFiling ?? filing[r.id],
      lastPlanned: lastPlanned[r.id],
      onPick: pick,
    );

    // Only under a typed query: the vocabulary's recents would bury the recipe
    // list.
    final ingredientHits = typed.isEmpty
        ? const <Ingredient>[]
        : ingredientSearch.results;
    final ingredientSection = <Widget>[
      if (ingredientHits.isNotEmpty) ...[
        // The vocabulary has its own tier: these rows can be guesses while the
        // recipe titles are spellings, or the reverse.
        if (ingredientSearch.guessed)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: DidYouMeanHeader(),
          ),
        Padding(
          padding: EdgeInsets.only(
            top: ingredientSearch.guessed ? 0 : 14,
            bottom: 4,
          ),
          child: Text('FOODS', style: ansiLabel()),
        ),
        for (final (i, ing) in ingredientHits.indexed) ...[
          if (i > 0) Container(height: 1, color: AnsiColors.line),
          IngredientRow(
            ingredient: ing,
            onPick: (picked) =>
                Navigator.of(context).pop(PickedIngredientMeal(picked)),
          ),
        ],
      ],
    ];

    // What is cooked already and what is planned already lead the list and
    // scroll with it: a long Leftovers block must not push the recipes out of
    // reach.
    final leading = <Widget>[
      if ((leftovers.isNotEmpty || offered.isNotEmpty) &&
          query.value.isEmpty) ...[
        UseUpBlock(
          leftovers: leftovers,
          suggestions: offered,
          onPickRecipe: (s) {
            final real = recipes.where((r) => r.id == s.recipeId);
            pick(
              real.isNotEmpty
                  ? real.first
                  : RecipeSummary(
                      id: s.recipeId,
                      title: s.title,
                      servingsBase: null,
                    ),
            );
          },
          onWhatsLeft: useUp == null
              ? null
              : () => unawaited(showWhatsLeftSheet(context, useUp)),
          onPick: (left) {
            final real = recipes.where((r) => r.id == left.recipeId);
            Navigator.of(context).pop(
              PickedLeftover(
                left,
                real.isNotEmpty
                    ? real.first
                    : RecipeSummary(
                        // Leftovers offers only a recipe's row.
                        id: left.recipeId!,
                        title: left.title,
                        servingsBase: null,
                      ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
      ],
      if (alreadyThisWeek.isNotEmpty && query.value.isEmpty) ...[
        _AlreadyThisWeek(
          items: alreadyThisWeek,
          onPick: (id, title) {
            // Hand the confirm sheet the real summary (shelf life drives
            // its "same batch" hint); a fabricated one only if the recipe
            // vanished mid-build.
            final real = recipes.where((r) => r.id == id);
            pick(
              real.isNotEmpty
                  ? real.first
                  : RecipeSummary(id: id, title: title, servingsBase: null),
            );
          },
        ),
        const SizedBox(height: 12),
      ],
    ];

    final body = switch (tab.value) {
      1 => _BooksList(
        library: library,
        recipes: recipes,
        matches: matches,
        row: row,
        leading: leading,
        trailing: ingredientSection,
      ),
      2 => _FavoritesList(
        recipes: [
          for (final r in recipes)
            if (r.favorite && matches(r.title)) r,
        ],
        query: typed,
        row: row,
        leading: leading,
        trailing: ingredientSection,
      ),
      _ => _RecentList(
        recipes: _recentOrder(
          // One that says no servings can be made ahead on a day. A feast's
          // dish and what was had instead are eaten, so there it is found
          // only by its name, or in its book.
          recipes
              .where(
                (r) => typed.isEmpty
                    ? weekStart != null || r.servingsBase != null
                    : matches(r.title),
              )
              .toList(),
          lastPlanned,
        ),
        query: typed,
        bare: recipes.isEmpty
            ? 'No recipes yet'
            : 'No recipe says how many it serves yet. Search, or look in '
                  'Books.',
        row: row,
        leading: leading,
        trailing: ingredientSection,
      ),
    };

    return PickerShell(
      title: instead ? 'Had instead' : 'Add a meal',
      subtitle:
          'to · ${ref.watch(weekShapeProvider).labelFull(dayOfWeek)}, $slot',
      // One field searches both corpora — that is what makes it one door.
      searchHint: 'Search recipes and foods',
      onQueryChanged: (q) {
        query.value = q;
        unawaited(ingredientSearch.run(q));
      },
      aboveList: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PickerTabs(
            labels: const ['Recent', 'Books', 'Favorites'],
            index: tab.value,
            onChanged: (i) => tab.value = i,
          ),
          // Nothing was spelled right, so the rows below are guesses and say
          // so.
          if (guessing) ...[
            const SizedBox(height: 12),
            const DidYouMeanHeader(),
          ],
        ],
      ),
      body: body,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // When the typed words hit no recipe and no ingredient, offer to plan
          // the words as a meal eaten out; for what was had instead, always.
          if (instead
              ? typed.isNotEmpty
              : _nothingMatched(
                  query: query.value,
                  recipeTier: tier,
                  ingredientHits: ingredientHits,
                  searchedQuery: ingredientSearch.query,
                ))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DashedAction(
                icon: FLucideIcons.plus,
                label: noteItLabel(query.value),
                onTap: () => Navigator.of(
                  context,
                ).pop(PickedMealOut(query.value.trim())),
              ),
            ),
          if (!instead)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Navigator.of(context).pop();
                context.pushOnce('/recipes/new');
              },
              child: DashedBorderBox(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      FLucideIcons.plus,
                      size: 12,
                      color: AnsiColors.herb,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'new recipe',
                      textAlign: TextAlign.center,
                      style: ansiMono(
                        size: 11,
                        color: AnsiColors.herb,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (members.isNotEmpty) ...[
            const SizedBox(height: 10),
            _EatingFooter(members: members),
          ],
        ],
      ),
    );
  }
}

/// `note “Office lunch” · not cooked, not bought`.
String noteItLabel(String query) =>
    'note “${query.trim()}” · $kNotCookedNotBought';

/// Whether the typed words found nothing. An empty query offers nothing;
/// [recipeTier] is null only when no title hit at any tier; any ingredient hit
/// is an answer; and [searchedQuery] must have caught up with [query], because
/// the vocabulary search is asynchronous.
bool _nothingMatched({
  required String query,
  required SearchTier? recipeTier,
  required List<Ingredient> ingredientHits,
  required String searchedQuery,
}) {
  final typed = query.trim();
  return typed.isNotEmpty &&
      recipeTier == null &&
      ingredientHits.isEmpty &&
      searchedQuery.trim() == typed;
}

/// "Eating: Ada & Jun · shared" — who the plan feeds. Eaters are chosen on the
/// confirm sheet.
class _EatingFooter extends StatelessWidget {
  const _EatingFooter({required this.members});

  final List<Member> members;

  @override
  Widget build(BuildContext context) {
    final names = members.map((m) => m.displayName).join(' & ');
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: 'Eating: ',
              style: ansiMono(size: 10, color: AnsiColors.muted),
              children: [
                TextSpan(
                  text: names,
                  style: ansiMono(size: 10, weight: FontWeight.w600),
                ),
                if (members.length > 1)
                  TextSpan(
                    text: ' · shared',
                    style: ansiMono(size: 10, color: AnsiColors.muted),
                  ),
              ],
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        for (final (i, m) in members.indexed)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: EaterAvatar(member: m, color: memberColor(i)),
          ),
      ],
    );
  }
}

class _AlreadyThisWeek extends ConsumerWidget {
  const _AlreadyThisWeek({required this.items, required this.onPick});

  final Map<String, ({String title, List<int> days})> items;
  final void Function(String id, String title) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AnsiColors.herbSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Already this week',
            style: ansiMono(
              size: 10,
              color: AnsiColors.herbDeep,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in items.entries)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPick(e.key, e.value.title),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AnsiColors.surface,
                      border: Border.all(color: AnsiColors.line),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          e.value.title,
                          style: ansiSans(
                            size: 13,
                            color: AnsiColors.herbDeep,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          // Every day it is planned: `Fri + Sat`.
                          e.value.days
                              .map(ref.watch(weekShapeProvider).labelShort)
                              .join(' + '),
                          style: ansiMono(size: 9, color: AnsiColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Recently planned first (newest last-planned date leading), then
/// never-planned recipes in the list's own order.
List<RecipeSummary> _recentOrder(
  List<RecipeSummary> recipes,
  Map<String, DateTime> lastPlanned,
) {
  final planned = [
    for (final r in recipes)
      if (lastPlanned.containsKey(r.id)) r,
  ]..sort((a, b) => lastPlanned[b.id]!.compareTo(lastPlanned[a.id]!));
  return [
    ...planned,
    for (final r in recipes)
      if (!lastPlanned.containsKey(r.id)) r,
  ];
}

/// The sentence an empty list says. With no [query] the shelf is bare and
/// [bare] points at the door that fills it; with one, the line names [shelf]
/// and says the words back.
String emptyPickerLine({
  required String query,
  required String bare,
  required String shelf,
}) => query.isEmpty ? bare : 'Nothing in $shelf matches “$query”.';

class _RecentList extends StatelessWidget {
  const _RecentList({
    required this.recipes,
    required this.query,
    required this.bare,
    required this.row,
    this.leading = const [],
    this.trailing = const [],
  });

  /// The Leftovers and *Already this week* blocks, at the head of the scroll.
  final List<Widget> leading;

  final List<RecipeSummary> recipes;

  /// What was typed, trimmed — empty when this is the browse surface.
  final String query;

  final Widget Function(RecipeSummary r, {Filing? explicitFiling}) row;

  /// The line an empty list says while nothing is typed.
  final String bare;

  /// The ingredients section, in the same scroll view.
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    // An ingredient hit is still an answer, so only both sections empty is an
    // empty screen.
    if (recipes.isEmpty && trailing.isEmpty) {
      return _EmptyList(
        leading: leading,
        line: emptyPickerLine(query: query, bare: bare, shelf: 'the Library'),
      );
    }
    return ListView(
      children: [...leading, for (final r in recipes) row(r), ...trailing],
    );
  }
}

class _FavoritesList extends StatelessWidget {
  const _FavoritesList({
    required this.recipes,
    required this.query,
    required this.row,
    this.leading = const [],
    this.trailing = const [],
  });

  final List<Widget> leading;
  final List<RecipeSummary> recipes;
  final String query;
  final Widget Function(RecipeSummary r, {Filing? explicitFiling}) row;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    if (recipes.isEmpty && trailing.isEmpty) {
      return _EmptyList(
        leading: leading,
        line: emptyPickerLine(
          query: query,
          bare: 'No favorites yet. Star a recipe from its page.',
          shelf: 'your favorites',
        ),
      );
    }
    return ListView(
      children: [...leading, for (final r in recipes) row(r), ...trailing],
    );
  }
}

class _BooksList extends StatelessWidget {
  const _BooksList({
    required this.library,
    required this.recipes,
    required this.matches,
    required this.row,
    this.leading = const [],
    this.trailing = const [],
  });

  final List<Widget> leading;

  final List<Book> library;
  final List<RecipeSummary> recipes;
  final bool Function(String title) matches;
  final Widget Function(RecipeSummary r, {Filing? explicitFiling}) row;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    // The Library aggregate's summaries carry no macros; prefer the list-row
    // summary where one exists.
    final byId = {for (final r in recipes) r.id: r};
    return ListView(
      children: [
        ...leading,
        for (final b in library) ...[
          for (final s in b.sections)
            for (final r in s.recipes)
              if (matches(r.title))
                row(
                  byId[r.id] ?? r,
                  explicitFiling: (book: b.name, section: s.name),
                ),
          for (final r in b.unsectioned)
            if (matches(r.title))
              row(
                byId[r.id] ?? r,
                explicitFiling: (book: b.name, section: null),
              ),
        ],
        ...trailing,
      ],
    );
  }
}

/// A list with nothing to show but its [leading] blocks, then [line].
class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.leading, required this.line});

  final List<Widget> leading;
  final String line;

  @override
  Widget build(BuildContext context) {
    final words = Text(
      line,
      textAlign: TextAlign.center,
      style: ansiMono(size: 12, color: AnsiColors.muted),
    );
    if (leading.isEmpty) return Center(child: words);
    return ListView(
      children: [
        ...leading,
        Padding(padding: const EdgeInsets.only(top: 24), child: words),
      ],
    );
  }
}

class _RecipeRow extends StatelessWidget {
  const _RecipeRow({
    required this.recipe,
    required this.filing,
    required this.lastPlanned,
    required this.onPick,
  });

  final RecipeSummary recipe;
  final Filing? filing;
  final DateTime? lastPlanned;
  final ValueChanged<RecipeSummary> onPick;

  @override
  Widget build(BuildContext context) {
    final f = filing;
    final fileUnder = [
      if (f != null) f.book,
      if (f?.section != null) f!.section!,
    ].join(' · ');
    final planned = lastPlanned;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onPick(recipe),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AnsiColors.surface,
          border: Border.all(color: AnsiColors.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _RecipeThumb(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recipe.title.isEmpty ? 'Untitled recipe' : recipe.title,
                    style: ansiSerif(size: AnsiType.row),
                  ),
                  if (fileUnder.isNotEmpty || planned != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            fileUnder,
                            style: ansiMono(size: 10, color: AnsiColors.muted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (planned != null)
                          Text(
                            formatLastPlanned(planned, DateTime.now()),
                            style: ansiMono(size: 10, color: AnsiColors.muted),
                          ),
                      ],
                    ),
                  ],
                  _ShelfChips(recipe: recipe),
                  _MacroLine(recipe: recipe),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(FLucideIcons.plus, size: 18, color: AnsiColors.herb),
          ],
        ),
      ),
    );
  }
}

/// The shelf-life chips (keeps N d with the freshness bar · freezable · best
/// fresh).
class _ShelfChips extends StatelessWidget {
  const _ShelfChips({required this.recipe});

  final RecipeSummary recipe;

  @override
  Widget build(BuildContext context) {
    final keeps = recipe.keepsForDays;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          if (keeps != null)
            _Pill(text: 'keeps $keeps d', freshness: true)
          else if (!recipe.freezable)
            const _Pill(text: 'best fresh'),
          if (recipe.freezable) const _Pill(text: 'freezable'),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.freshness = false});

  final String text;
  final bool freshness;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AnsiColors.herbSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (freshness) ...[
            const FreshnessBar(width: 16, height: 5),
            const SizedBox(width: 5),
          ],
          Text(text, style: ansiMono(size: 9.5, color: AnsiColors.herbDeep)),
        ],
      ),
    );
  }
}

/// `serves 4 · ~520 kcal · 31P /serving`, `makes 80 g · ~312 kcal · 11P per
/// 100 g` for a recipe that says no servings, or the `incomplete` badge and
/// its reason — never zeros.
class _MacroLine extends StatelessWidget {
  const _MacroLine({required this.recipe});

  final RecipeSummary recipe;

  @override
  Widget build(BuildContext context) {
    final size = recipeSizeText(recipe.servingsBase, recipe.yields);
    final summary = recipe.macros;
    if (summary == null) {
      if (size == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          size,
          style: ansiMono(size: 10, color: AnsiColors.herbDeep),
        ),
      );
    }
    final basis = recipe.figureBasis;
    final macros = basis.macrosOf(summary);
    final lead = size == null ? '' : '$size · ';
    if (macros != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text.rich(
          TextSpan(
            text:
                '$lead~${formatKcal(macros.kcal)} kcal · '
                '${formatGrams(macros.protein)}P',
            style: ansiMono(size: 10, color: AnsiColors.herbDeep),
            children: [
              TextSpan(
                text: basis == FigureBasis.serving
                    ? ' /serving'
                    : ' ${basis.per}',
                style: ansiMono(size: 10, color: AnsiColors.muted),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          if (lead.isNotEmpty)
            Text(lead, style: ansiMono(size: 10, color: AnsiColors.muted)),
          const IncompleteBadge(),
          // The reason wraps rather than clipping; nested reasons run long.
          Expanded(
            child: Text(
              ' ${incompleteNote(summary)}',
              style: ansiMono(size: 10, color: AnsiColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// A placeholder recipe thumbnail (photos need Storage — deferred).
class _RecipeThumb extends StatelessWidget {
  const _RecipeThumb();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AnsiColors.herbSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      child: const Icon(
        FLucideIcons.cookingPot,
        size: 18,
        color: AnsiColors.herb,
      ),
    );
  }
}
