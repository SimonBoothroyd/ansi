/// *Make a batch*: a recipe made ahead on a day with nobody eating it. How
/// many, what the shop gets and what it is good till; and, from a batch
/// already on a day, the same sheet to change it or take it off.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/week_shape.dart';
import '../../../core/words.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/ansi_toast.dart';
import '../../../shared/write.dart';
import '../../account/data/household_providers.dart';
import '../../cook_plan/data/cook_plan_providers.dart';
import '../../cook_plan/domain/made_batch.dart';
import '../../cook_plan/presentation/made_batch_format.dart';
import '../../cook_plan/presentation/made_batch_view_models.dart';
import '../../recipes/domain/component_math.dart';
import '../../recipes/domain/effective_lines.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import '../data/planning_providers.dart';
import 'meal_fields.dart';
import 'optional_door.dart';
import 'week_view_models.dart';

/// Opens *Make a batch* of [recipe] on [dayOfWeek]. Resolves to true when the
/// cook would rather eat it as a meal, which the caller then asks about.
Future<bool> showMakeBatchSheet(
  BuildContext context, {
  required DateTime weekStart,
  required int dayOfWeek,
  required RecipeSummary recipe,
}) async {
  // Picks a closed sheet left are never this one's.
  ProviderScope.containerOf(
    context,
    listen: false,
  ).invalidate(optionalPicksProvider(isoDateOf(weekStart), recipe.id));
  return await showAnsiSheet<bool>(
        context: context,
        builder: (_) => _MakeBatchSheet(
          weekStart: weekStart,
          dayOfWeek: dayOfWeek,
          recipeId: recipe.id,
          title: recipe.title,
          says: recipe,
        ),
      ) ??
      false;
}

/// Opens [batch] as it stands, to change how much it makes or take it off its
/// day.
Future<void> showMadeBatchSheet(
  BuildContext context, {
  required DateTime weekStart,
  required int dayOfWeek,
  required MadeBatch batch,
}) => showAnsiSheet<bool>(
  context: context,
  builder: (_) => _MakeBatchSheet(
    weekStart: weekStart,
    dayOfWeek: dayOfWeek,
    recipeId: batch.recipeId,
    title: batch.title,
    batch: batch,
  ),
);

class _MakeBatchSheet extends HookConsumerWidget {
  const _MakeBatchSheet({
    required this.weekStart,
    required this.dayOfWeek,
    required this.recipeId,
    required this.title,
    this.says,
    this.batch,
  });

  final DateTime weekStart;
  final int dayOfWeek;
  final String recipeId;
  final String title;

  /// The recipe as the picker had it, while the list is still loading.
  final RecipeSummary? says;

  /// The batch being changed, or null for a new one.
  final MadeBatch? batch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batch = this.batch;
    final batches = useState(batch?.batches ?? 1);
    // Single-shot: a second tap while the write is in flight would make it
    // twice.
    final saving = useState(false);
    final shape = ref.watch(weekShapeProvider);
    final day = shape.labelFull(dayOfWeek);
    final madeOn = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + dayOfWeek,
    );
    final weekKey = isoDateOf(weekStart);
    final summary =
        ref
            .watch(recipeListProvider)
            .asData
            ?.value
            .where((r) => r.id == recipeId)
            .firstOrNull ??
        says;
    final makes = batchMakesText(
      batches.value,
      summary?.yields ?? const <YieldDenomination>[],
    );
    final till = goodTillOf(madeOn, summary?.keepsForDays);
    final shop = _onTheShop(ref, weekKey, madeOn);

    Future<void> save() async {
      if (saving.value) return;
      saving.value = true;
      final repo = ref.read(madeBatchRepositoryProvider);
      final variants = ref.read(weekVariantRepositoryProvider);
      final picks = ref.read(optionalPicksProvider(weekKey, recipeId));
      final saved = await ref.writeOk(
        context,
        batch == null ? 'put that batch on $day' : 'change that batch',
        () async {
          if (batch != null) {
            await repo.setBatchSize(batch.id, batches.value);
            return;
          }
          // Before the batch: each is safe to write twice, so a retry after
          // a failure still makes one batch.
          for (final MapEntry(key: lineId, value: included) in picks.entries) {
            await variants.setLineIncluded(
              weekStart,
              recipeId,
              lineId,
              included: included,
            );
          }
          await repo.makeBatch(
            recipeId: recipeId,
            batches: batches.value,
            madeOn: madeOn,
          );
        },
      );
      if (!context.mounted) return;
      if (!saved) {
        saving.value = false;
        return;
      }
      popIfCurrent<bool>(context, false);
    }

    return AnsiSheetShell(
      title: title,
      subtitle: ['to · $day', ?makes].join(' · '),
      centerTitle: false,
      dismiss: AnsiSheetDismiss.none,
      topPadding: 16,
      scrollable: true,
      children: [
        const SizedBox(height: 14),
        _Fact(
          label: 'Make',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              MealStepButton(
                icon: FLucideIcons.minus,
                semanticsLabel: 'Fewer batches',
                onTap: () => batches.value = batches.value > 0.5
                    ? batches.value - 0.5
                    : batches.value,
              ),
              SizedBox(
                width: 104,
                child: Text(
                  batchCountText(batches.value),
                  textAlign: TextAlign.center,
                  style: ansiMono(size: 15, weight: FontWeight.w600),
                ),
              ),
              MealStepButton(
                icon: FLucideIcons.plus,
                semanticsLabel: 'More batches',
                onTap: () => batches.value += 0.5,
              ),
            ],
          ),
        ),
        const _Fact(label: 'Eating it', value: 'no one, it’s made ahead'),
        if (shop != null) _Fact(label: 'On the shop', value: shop),
        _Fact(
          label: 'Good till',
          value: till == null
              ? 'the recipe doesn’t say how long it keeps'
              : formatDayMonth(till),
        ),
        if (batch == null)
          OptionalInRecipeDoor(
            recipeId: recipeId,
            weekKey: weekKey,
            day: dayOfWeek,
          ),
        const SizedBox(height: 14),
        Text(
          batch == null
              ? 'Recipes that use it take it from the jar, until you say it’s '
                    'all gone. Cook counts what’s left.'
              : 'Recipes take it from the jar until you say it’s all gone, on '
                    'Cook, which counts what’s left.',
          style: ansiMono(size: 11, color: AnsiColors.muted),
        ),
        const SizedBox(height: 16),
        FButton(
          onPress: saving.value ? null : save,
          child: Text(batch == null ? 'Make on $day' : 'Save'),
        ),
        const SizedBox(height: 6),
        if (batch != null)
          _Link(
            label: 'Take it off $day',
            onTap: () => unawaited(_remove(context, ref, batch, day)),
          )
        else
          _Link(
            label: summary?.servingsBase == null
                ? 'Eat it as a meal: set servings'
                : 'Eat it as a meal instead',
            onTap: () => popIfCurrent<bool>(context, true),
          ),
      ],
    );
  }

  /// What the batch puts on the week's shop: `6 ingredients`, and any
  /// sub-recipe with no jar of its own. Null while the recipe loads.
  String? _onTheShop(WidgetRef ref, String weekKey, DateTime madeOn) {
    final recipe = ref.watch(recipeByIdProvider(recipeId)).asData?.value;
    final week = ref.watch(weekOverridesForProvider(weekKey)).asData?.value;
    if (recipe == null || week == null) return null;
    final picks = ref.watch(optionalPicksProvider(weekKey, recipeId));
    final jars = ref.watch(madeBatchesProvider).asData?.value ?? const [];
    final all = [for (final group in recipe.groups) ...group.items];
    final overrides = week[recipeId] ?? const [];
    final kept = effectiveLines(all, overrides: overrides).kept;
    final keptIds = {for (final line in kept) line.id};
    final lines = [
      for (final line in kept)
        if (picks[line.id] ?? true) line,
      // Picked in here and not written yet.
      for (final line in all)
        if (!keptIds.contains(line.id) && (picks[line.id] ?? false)) line,
    ];
    final foods = {
      for (final line in lines)
        if (line.subRecipeId == null && !line.ingredientDeleted)
          line.ingredientId ?? line.ingredientName,
    };
    final subs = {
      for (final line in lines)
        if (line.subRecipeId case final id?
            when jarsFor(jars, id, madeOn).isEmpty)
          line.subRecipe?.title ?? line.ingredientName,
    };
    final parts = [
      if (foods.isNotEmpty || subs.isEmpty)
        '${foods.length} ${plural(foods.length, 'ingredient')}',
      for (final title in subs) 'what $title needs',
    ];
    return parts.join(' and ');
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    MadeBatch batch,
    String day,
  ) => removeMadeBatch(
    context,
    ref,
    batch,
    day: day,
    onRemoved: () {
      if (context.mounted) popIfCurrent<bool>(context, false);
    },
  );
}

/// Takes [batch] off [day], with an Undo that puts back the same one.
Future<void> removeMadeBatch(
  BuildContext context,
  WidgetRef ref,
  MadeBatch batch, {
  required String day,
  VoidCallback? onRemoved,
}) async {
  final repo = ref.read(madeBatchRepositoryProvider);
  // Captured before the write: the undo fires after this row is gone.
  final container = ProviderScope.containerOf(context, listen: false);
  final host = hostContextOf(context);
  final removed = await ref.writeOk(
    context,
    'take that batch off $day',
    () => repo.removeBatch(batch.id),
  );
  if (!removed) return;
  onRemoved?.call();
  showAnsiUndoToast(
    // The host outlives the row.
    // ignore: use_build_context_synchronously
    host.context,
    what: 'Removed ${batch.title} from $day.',
    detail: batchCountText(batch.batches),
    onUndo: () => unawaited(
      container.write(
        host,
        'put that batch back',
        () => repo.restoreBatch(batch.id),
      ),
    ),
  );
}

/// One fact of the sheet, its label on the left.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, this.value, this.child});

  final String label;
  final String? value;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: kAnsiTouchTarget),
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AnsiColors.line)),
    ),
    child: Row(
      children: [
        Text(label, style: ansiSans(size: 13, color: AnsiColors.muted)),
        const SizedBox(width: 12),
        Expanded(
          child:
              child ??
              Text(
                value ?? '',
                textAlign: TextAlign.end,
                style: ansiSans(size: 13),
              ),
        ),
      ],
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: AnsiTap(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: ansiSans(size: 13, color: AnsiColors.herbDeep),
            ),
          ),
          const SizedBox(width: 2),
          const Icon(
            FLucideIcons.chevronRight,
            size: 14,
            color: AnsiColors.herbDeep,
          ),
        ],
      ),
    ),
  );
}
