/// The controls a meal is described with: the picked-meal cards, the slot
/// picker, the eater row, the portions stepper and [MealBatchStrip]. Shared by
/// `confirm_meal_sheet.dart` and `meal_editor_sheet.dart`.
///
/// There is no day control: a sheet is opened with its day. Nothing here holds
/// state or talks to the repository.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/units/portions.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/incomplete_macros.dart';
import '../../../shared/week_strip.dart';
import '../../account/data/household_providers.dart';
import '../../books/presentation/text_prompt.dart';
import '../../cook_plan/domain/cook_plan.dart';
import '../../cook_plan/presentation/cook_format.dart' show CookTimelineSpec;
import '../../ingredients/presentation/ingredient_view_models.dart'
    show MacroDraft;
import '../../ingredients/presentation/macro_fields.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/presentation/component_format.dart';
import '../domain/planning.dart';
import '../domain/week_macros.dart';
import 'confirm_meal_sheet.dart' show SnackMeal;
import 'week_format.dart';
import 'week_widgets.dart';

/// The picked recipe, with its shelf life and per-serving line: real numbers or
/// the `incomplete` badge and reason, never zeros. [footer] is the door into
/// the recipe, so it is part of the card.
class MealRecipeCard extends StatelessWidget {
  const MealRecipeCard({required this.recipe, this.footer, super.key});

  final RecipeSummary recipe;

  /// Drawn inside the card, under the recipe.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final keeps = recipe.keepsForDays;
    final shelf = <String>[
      if (keeps != null) 'keeps $keeps d',
      if (recipe.freezable) 'freezable',
    ].join(' · ');
    final summary = recipe.macros;
    final perServing = summary?.perServing;
    final size = recipeSizeText(recipe.servingsBase, recipe.yields);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AnsiColors.surface,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AnsiColors.herbSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  FLucideIcons.cookingPot,
                  size: 20,
                  color: AnsiColors.herb,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe.title.isEmpty ? 'Untitled recipe' : recipe.title,
                      style: ansiSerif(size: AnsiType.row),
                    ),
                    if (shelf.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          shelf,
                          style: ansiMono(size: 10, color: AnsiColors.muted),
                        ),
                      ),
                    if (perServing != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text.rich(
                          TextSpan(
                            text:
                                '$size · '
                                '~${perServing.kcal.round()} kcal · '
                                '${perServing.protein.round()}P',
                            style: ansiMono(
                              size: 10,
                              color: AnsiColors.herbDeep,
                            ),
                            children: [
                              TextSpan(
                                text: ' /serving',
                                style: ansiMono(
                                  size: 10,
                                  color: AnsiColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (summary != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(
                          children: [
                            const IncompleteBadge(),
                            Text(
                              ' ${incompleteNote(summary)}',
                              style: ansiMono(
                                size: 10,
                                color: AnsiColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          ?footer,
        ],
      ),
    );
  }
}

/// The confirm sheet's card for a bare ingredient: the amount the quantity
/// sheet settled and, when the row can be weighed, what one portion comes to. A
/// stub says so through [IncompleteBadge].
class MealSnackCard extends StatelessWidget {
  const MealSnackCard({required this.snack, super.key});

  final SnackMeal snack;

  @override
  Widget build(BuildContext context) {
    final entry = PlanEntry(
      id: '',
      dayOfWeek: 0,
      mealSlot: '',
      ingredientId: snack.ingredient.id,
      ingredientName: snack.ingredient.canonicalName,
      quantity: snack.quantity,
      unit: snack.unit,
      measureId: snack.measure?.id,
      measure: snack.measure,
      nutrition: (
        macros: snack.ingredient.macros,
        basis: snack.ingredient.macrosBasis,
        densityGPerMl: snack.ingredient.densityGPerMl,
        pieceBasisAmount: snack.ingredient.pieceBasisAmount,
      ),
    );
    final weighed = ingredientPortionMacros(entry, entry.nutrition);
    final perPortion = weighed.perPortion;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AnsiColors.surface,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AnsiColors.herbSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              FLucideIcons.apple,
              size: 20,
              color: AnsiColors.herb,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(snack.ingredient.canonicalName, style: ansiSans(size: 15)),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    snackAmount(entry),
                    style: ansiMono(size: 10, color: AnsiColors.muted),
                  ),
                ),
                if (perPortion != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text.rich(
                      TextSpan(
                        text:
                            '~${perPortion.kcal.round()} kcal · '
                            '${perPortion.protein.round()}P',
                        style: ansiMono(size: 10, color: AnsiColors.herbDeep),
                        children: [
                          TextSpan(
                            text: ' /portion',
                            style: ansiMono(size: 10, color: AnsiColors.muted),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (weighed.reason != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      children: [
                        const IncompleteBadge(),
                        Text(
                          ' ${incompleteLineNote(weighed.reason!)}',
                          style: ansiMono(size: 10, color: AnsiColors.muted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The confirm sheet's card for a meal eaten out: the words, and that it is not
/// cooked and not bought.
class MealOutCard extends StatelessWidget {
  const MealOutCard({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AnsiColors.surface,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AnsiColors.paper,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              FLucideIcons.arrowUpRight,
              size: 20,
              color: AnsiColors.muted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: ansiSans(
                    size: 15,
                  ).copyWith(fontStyle: FontStyle.italic),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      const OutTag(),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          kNotCookedNotBought,
                          style: ansiMono(size: 10, color: AnsiColors.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The optional fold for a meal eaten out: per-portion figures on the shared
/// macro keypad ([MacroFields]). Left empty, the meal is placed uncounted; an
/// incomplete panel is not written ([MacroDraft.isCoherent]), and only that
/// state gets a note.
class MealMacrosFold extends StatelessWidget {
  const MealMacrosFold({
    required this.draft,
    required this.onChanged,
    super.key,
  });

  final MacroDraft draft;
  final ValueChanged<MacroDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final note = mealMacrosFoldNote(draft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AnsiMicroLabel('Macros · per portion', suffix: 'optional'),
        MacroFields(draft: draft, onChanged: onChanged),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              note,
              style: ansiMono(size: 10, color: AnsiColors.muted),
            ),
          ),
      ],
    );
  }
}

/// The fold's note: only an incomplete panel, which will not be saved, says
/// anything. Null for nothing stated and for a whole panel.
String? mealMacrosFoldNote(MacroDraft draft) =>
    draft.allBlank || draft.isCoherent ? null : 'fill in all four or none';

/// The slot picker: the default slots, any custom slot the meal already
/// carries, and a trailing `+` for a new one (`meal_slot` is free text).
class MealSlotPicker extends StatelessWidget {
  const MealSlotPicker({
    required this.slot,
    required this.onChanged,
    super.key,
  });

  final String slot;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final slots = [
      ...kDefaultMealSlots,
      if (!kDefaultMealSlots.contains(slot)) slot,
    ];
    return Row(
      children: [
        Expanded(
          child: FSelect<String>.rich(
            format: (v) => v,
            control: FSelectControl<String>.lifted(
              value: slot,
              onChange: (v) {
                if (v != null) onChanged(v);
              },
            ),
            children: [
              for (final s in slots) FSelectItem(title: Text(s), value: s),
            ],
          ),
        ),
        const SizedBox(width: 8),
        FButton.icon(
          variant: FButtonVariant.secondary,
          onPress: () async {
            final custom = await promptForText(
              context,
              title: 'Custom meal',
              hint: 'e.g. Brunch, Snack',
              confirm: 'Use',
            );
            if (custom != null && custom.trim().isNotEmpty) {
              onChanged(custom.trim());
            }
          },
          child: const Icon(FLucideIcons.plus),
        ),
      ],
    );
  }
}

/// Who's eating: the roster as avatar + name, dimmed when not selected.
class MealEaterPicker extends StatelessWidget {
  const MealEaterPicker({
    required this.members,
    required this.selected,
    required this.onToggle,
    super.key,
  });

  final List<Member> members;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, m) in members.indexed)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onToggle(m.id),
              child: Row(
                children: [
                  EaterAvatar(
                    member: m,
                    color: memberColor(i),
                    dimmed: !selected.contains(m.id),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    m.displayName,
                    style: ansiSans(
                      size: 13,
                      color: selected.contains(m.id)
                          ? AnsiColors.ink
                          : AnsiColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Portions: the eaters' usual (`1¾ portions — Ada 1 · Jun ¾`), or the
/// whole-number [override], whose small print names the figure it replaced. The
/// stepper moves in whole numbers.
class MealPortionsStepper extends StatelessWidget {
  const MealPortionsStepper({
    required this.portionsOverride,
    required this.eaterIds,
    required this.roster,
    required this.onChanged,
    super.key,
  });

  /// `plan_entry.portions`: null tracks the eaters.
  final int? portionsOverride;

  /// Who is eating, and the roster their factors and names come from.
  final List<String> eaterIds;
  final List<Member> roster;

  /// The new override, never below 1; null when a step lands back on the
  /// eaters' own total, which then tracks them again.
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final m in roster) m.id: m};
    final usual = eatersDemand(eaterIds, byId);
    final demand = portionsOverride?.toDouble() ?? usual;
    // Names in roster order, each with their own factor.
    final names = [
      for (final m in roster)
        if (eaterIds.contains(m.id))
          '${m.displayName} ${formatFraction(m.portionFactor)}',
    ].join(' · ');
    final tracks = portionsOverride == null;
    final note = tracks
        ? names.isEmpty
              ? null
              : '$names · their usual'
        : eaterIds.isEmpty
        ? 'manual override'
        : 'overrides the eaters’ ${formatFraction(usual)}'
              '${names.isEmpty ? '' : ' · $names'}';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatPortions(demand),
                style: ansiSans(size: 15, weight: FontWeight.w600),
              ),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(note, style: ansiMono(size: 10, color: AnsiColors.muted)),
              ],
            ],
          ),
        ),
        MealStepButton(
          icon: FLucideIcons.minus,
          onTap: () => onChanged(_overrideFor(demand.ceil() - 1, usual)),
        ),
        SizedBox(
          width: 40,
          child: Text(
            formatFraction(demand),
            textAlign: TextAlign.center,
            style: ansiMono(size: 16, weight: FontWeight.w600),
          ),
        ),
        MealStepButton(
          icon: FLucideIcons.plus,
          onTap: () => onChanged(_overrideFor(demand.floor() + 1, usual)),
        ),
      ],
    );
  }
}

/// [next] as an override of the eaters' [usual] total: never below 1, and
/// null on [usual] itself, so stepping back to it tracks the eaters again.
int? _overrideFor(int next, double usual) {
  final value = next < 1 ? 1 : next;
  return (value - usual).abs() < 1e-9 ? null : value;
}

/// One end of a stepper.
class MealStepButton extends StatelessWidget {
  const MealStepButton({
    required this.icon,
    required this.onTap,
    this.semanticsLabel,
    super.key,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return AnsiTap(
      onTap: onTap,
      semanticsLabel: semanticsLabel,
      color: AnsiColors.herb,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: AnsiColors.line),
          borderRadius: BorderRadius.circular(AnsiRadii.box),
        ),
        child: Icon(icon, size: 16),
      ),
    );
  }
}

/// The batch a meal being added would join, as the full week strip: the cook
/// day solid, the fridge days tinted, the new meal outlined, a freezer day when
/// it is reached frozen. Its caption says whose batch it is from, as the week
/// row's cook marker does; on the cook day itself it says nothing.
class MealBatchStrip extends ConsumerWidget {
  const MealBatchStrip({
    required this.recipe,
    required this.plannedDays,
    required this.newDay,
    super.key,
  });

  final RecipeSummary recipe;

  /// The days this week already plans the recipe on, one per meal.
  final List<int> plannedDays;
  final int newDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = batchSessionFor(
      plannedDays: plannedDays,
      newDay: newDay,
      keepsForDays: recipe.keepsForDays,
      freezable: recipe.freezable,
      freezerDays: recipe.freezerDays,
    );
    if (session == null) return const SizedBox.shrink();
    final shape = ref.watch(weekShapeProvider);
    final covered = session.coveredDays.toSet();
    return WeekStrip(
      days: CookTimelineSpec.of(session).stripDays(
        thisMeal: newDay,
        // Only the meals already placed eat from it; the new one is outlined.
        eats: plannedDays.where(covered.contains),
      ),
      shape: shape,
      caption: newDay == session.cookDay
          ? null
          : batchCaption(
              session.cookDay,
              shape,
              frozen: session.frozenDays.contains(newDay),
            ),
    );
  }
}
