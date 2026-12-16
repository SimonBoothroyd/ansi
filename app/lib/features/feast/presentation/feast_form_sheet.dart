/// The feast's one form: *New feast* from a day's add line, *Edit* from the
/// feast's avatars. Everything the plan needs from the cook, asked once.
///
/// New: *Plan the feast* saves the feast to the Week and goes straight into
/// planning; grey until there's a name and two dishes. Edit: *Plan again*
/// when a change the plan depends on was made, else *Done*; a feast with no
/// plan yet reads *Plan the feast*. *Delete the feast* takes it off with the
/// undo toast.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/claude_how_to.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/write.dart';
import '../../books/presentation/text_prompt.dart';
import '../../planning/domain/planning.dart';
import '../../planning/presentation/meal_fields.dart';
import '../../planning/presentation/recipe_picker_sheet.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../planning/presentation/week_widgets.dart';
import '../data/feast_providers.dart';
import '../domain/feast.dart';
import 'feast_planning_controller.dart';
import 'feast_view_models.dart';
import 'feast_week_row.dart';

/// *New feast* on day [dayOfWeek] of the week beginning [weekStart].
Future<void> showNewFeastSheet(
  BuildContext context, {
  required DateTime weekStart,
  required int dayOfWeek,
  String slot = 'Dinner',
}) => showAnsiSheet<void>(
  context: context,
  builder: (_) => FeastFormSheet(
    weekStart: weekStart,
    dayOfWeek: dayOfWeek,
    initial: FeastDraft(
      name: '',
      mealSlot: slot,
      eatAt: kFeastDefaultEatAt,
      eaterIds: const [],
      guests: 0,
      cooks: const [],
      dishes: const [],
    ),
  ),
);

/// *Edit*: the form with [feast]'s values.
Future<void> showFeastFormSheet(BuildContext context, {required Feast feast}) =>
    showAnsiSheet<void>(
      context: context,
      builder: (_) => FeastFormSheet(
        weekStart: feast.weekStart,
        dayOfWeek: feast.dayOfWeek,
        initial: feast.toDraft(),
        feast: feast,
      ),
    );

/// What the form's button says and does.
enum FeastFormAction { planTheFeast, planAgain, done }

/// The button for [draft]: a new feast or one with no plan plans; an edit
/// the plan depends on plans again; anything else is *Done*.
FeastFormAction feastFormAction({
  required FeastDraft initial,
  required FeastDraft draft,
  required bool isNew,
  required bool hasPlan,
}) {
  if (isNew || !hasPlan) return FeastFormAction.planTheFeast;
  return feastPlanAffected(initial, draft)
      ? FeastFormAction.planAgain
      : FeastFormAction.done;
}

class FeastFormSheet extends HookConsumerWidget {
  const FeastFormSheet({
    required this.weekStart,
    required this.dayOfWeek,
    required this.initial,
    this.feast,
    super.key,
  });

  final DateTime weekStart;
  final int dayOfWeek;
  final FeastDraft initial;

  /// The feast being edited; null for a new one.
  final Feast? feast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = useState(initial);
    final name = useTextEditingController(text: initial.name);
    final saving = useState(false);
    final members = ref.watch(membersProvider).asData?.value ?? const [];
    final isNew = feast == null;
    // A new feast's eaters are the people here, as a new meal's are.
    useEffect(() {
      if (isNew && draft.value.eaterIds.isEmpty && members.isNotEmpty) {
        draft.value = draft.value.copyWith(
          eaterIds: defaultEaterIds(members).toList(),
        );
      }
      return null;
    }, [members.length]);
    final hasPlan =
        !isNew &&
        (ref.watch(feastPlanRecordProvider(feast!.id)).asData?.value?.hasPlan ??
            false);
    final d = draft.value;
    final action = feastFormAction(
      initial: initial,
      draft: d,
      isNew: isNew,
      hasPlan: hasPlan,
    );
    final ready = d.canPlan || action == FeastFormAction.done;
    final day = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + dayOfWeek,
    );

    void set(FeastDraft next) => draft.value = next;

    Future<void> submit() async {
      if (saving.value || !ready) return;
      saving.value = true;
      final container = ProviderScope.containerOf(context, listen: false);
      final host = hostContextOf(context);
      final repo = ref.read(feastRepositoryProvider);
      final value = draft.value;
      final id = await container.write(host, 'save the feast', () async {
        final f = feast;
        if (f == null) {
          return repo.createFeast(
            weekStart: weekStart,
            dayOfWeek: dayOfWeek,
            draft: value,
          );
        }
        await repo.updateFeast(f.id, value);
        return f.id;
      });
      if (!context.mounted) return;
      saving.value = false;
      if (id == null) return;
      popIfCurrent<void>(context);
      if (action == FeastFormAction.done) return;
      // A fresh run: whatever the screen last showed was for other inputs.
      container.invalidate(feastPlanningControllerProvider(id));
      openClaudeDoor(
        host.context,
        () => host.context.pushOnce(feastPlanningRoute(id)),
      );
    }

    Future<void> addDish() async {
      final picked = await showRecipePickerSheet(
        context,
        dayOfWeek: dayOfWeek,
        slot: draft.value.mealSlot,
      );
      if (picked is! PickedRecipe || !context.mounted) return;
      final r = picked.recipe;
      final now = draft.value;
      if (now.dishes.any((x) => x.recipeId == r.id)) return;
      draft.value = now.copyWith(
        dishes: [
          ...now.dishes,
          FeastDishPick(
            recipeId: r.id,
            title: r.title,
            servingsBase: r.servingsBase,
          ),
        ],
      );
    }

    Future<void> someoneElse() async {
      final who = await promptForText(
        context,
        title: 'Someone else',
        hint: 'Their name',
        confirm: 'Add',
      );
      final name = who?.trim() ?? '';
      if (name.isEmpty || !context.mounted) return;
      final now = draft.value;
      final cook = FeastGuestCook(name);
      if (now.cooks.contains(cook)) return;
      draft.value = now.copyWith(cooks: [...now.cooks, cook]);
    }

    return AnsiSheetShell(
      dismiss: AnsiSheetDismiss.none,
      centerTitle: false,
      scrollable: true,
      topPadding: 16,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                isNew ? 'New feast' : initial.name,
                style: ansiSerif(size: AnsiType.heading),
              ),
            ),
            AnsiTap(
              onTap: () => Navigator.of(context).pop(),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Cancel',
                style: ansiSans(size: 14, color: AnsiColors.muted),
              ),
            ),
          ],
        ),
        Text(_longDay(day), style: ansiMono(size: 11, color: AnsiColors.muted)),
        const SizedBox(height: 14),
        const AnsiMicroLabel('Name'),
        FTextField(
          key: const ValueKey('feast-name'),
          hint: 'Christmas dinner',
          control: FTextFieldControl.managed(
            controller: name,
            onChange: (v) => set(draft.value.copyWith(name: v.text)),
          ),
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Slot'),
        MealSlotPicker(
          slot: d.mealSlot,
          onChanged: (s) => set(draft.value.copyWith(mealSlot: s)),
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Eat at'),
        _EatAtPicker(
          value: d.eatAt,
          onChanged: (m) => set(draft.value.copyWith(eatAt: m)),
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Who’s eating'),
        MealEaterPicker(
          members: members,
          selected: d.eaterIds.toSet(),
          onToggle: (id) {
            final now = draft.value;
            set(
              now.copyWith(
                eaterIds: now.eaterIds.contains(id)
                    ? [
                        for (final e in now.eaterIds)
                          if (e != id) e,
                      ]
                    : [...now.eaterIds, id],
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Guests'),
        Row(
          children: [
            FButton.icon(
              key: const ValueKey('feast-guests-less'),
              variant: FButtonVariant.ghost,
              onPress: d.guests > 0
                  ? () => set(draft.value.copyWith(guests: d.guests - 1))
                  : null,
              child: const Icon(FLucideIcons.minus, size: 16),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '${d.guests}',
                textAlign: TextAlign.center,
                style: ansiMono(size: 15, weight: FontWeight.w600),
              ),
            ),
            FButton.icon(
              key: const ValueKey('feast-guests-more'),
              variant: FButtonVariant.ghost,
              onPress: d.guests < 99
                  ? () => set(draft.value.copyWith(guests: d.guests + 1))
                  : null,
              child: const Icon(FLucideIcons.plus, size: 16),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Who’s cooking'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, m) in members.indexed)
              AnsiChip(
                key: ValueKey('feast-cook-${m.id}'),
                label: m.displayName,
                icon: EaterAvatar(member: m, color: memberColor(i)),
                selected: d.cooks.contains(FeastMemberCook(m.id)),
                onTap: () {
                  final now = draft.value;
                  final cook = FeastMemberCook(m.id);
                  set(
                    now.copyWith(
                      cooks: now.cooks.contains(cook)
                          ? [
                              for (final c in now.cooks)
                                if (c != cook) c,
                            ]
                          : [...now.cooks, cook],
                    ),
                  );
                },
              ),
            for (final c in d.cooks.whereType<FeastGuestCook>())
              AnsiChip(
                label: c.name,
                selected: true,
                onTap: () => set(
                  draft.value.copyWith(
                    cooks: [
                      for (final x in draft.value.cooks)
                        if (x != c) x,
                    ],
                  ),
                ),
              ),
            AnsiChip(
              key: const ValueKey('feast-someone-else'),
              label: 'Someone else…',
              selected: false,
              onTap: () => unawaited(someoneElse()),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Dishes'),
        for (final dish in d.dishes)
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(dish.title, style: ansiSans(size: 15)),
                ),
              ),
              AnsiTap(
                onTap: () {
                  final now = draft.value;
                  set(
                    now.copyWith(
                      dishes: [
                        for (final x in now.dishes)
                          if (x.recipeId != dish.recipeId) x,
                      ],
                      scaleToRecipeId: now.scaleToRecipeId == dish.recipeId
                          ? () => null
                          : null,
                    ),
                  );
                },
                semanticsLabel: 'Take ${dish.title} off',
                color: AnsiColors.muted,
                padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                child: const Icon(FLucideIcons.minus, size: 16),
              ),
            ],
          ),
        AnsiTap(
          key: const ValueKey('feast-add-dish'),
          onTap: () => unawaited(addDish()),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(FLucideIcons.plus, size: 12, color: AnsiColors.herb),
              const SizedBox(width: 6),
              Text(
                'Add a dish',
                style: ansiSans(size: 14, color: AnsiColors.herb),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const AnsiMicroLabel('Scale to'),
        FSelect<String>.rich(
          key: const ValueKey('feast-scale-to'),
          format: (v) => v.isEmpty
              ? feastScaleEveryoneLabel(d.eating)
              : feastScaleDishLabel(
                  d.dishes.firstWhere((x) => x.recipeId == v),
                ),
          control: FSelectControl<String>.lifted(
            value: d.scaleToDish?.recipeId ?? '',
            onChange: (v) => set(
              draft.value.copyWith(
                scaleToRecipeId: () => v == null || v.isEmpty ? null : v,
              ),
            ),
          ),
          children: [
            FSelectItem(
              title: Text(feastScaleEveryoneLabel(d.eating)),
              value: '',
            ),
            for (final dish in d.dishes)
              FSelectItem(
                title: Text(feastScaleDishLabel(dish)),
                value: dish.recipeId,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          feastScaleResult(d),
          key: const ValueKey('feast-scale-result'),
          style: ansiMono(size: 11, color: AnsiColors.muted),
        ),
        const SizedBox(height: 18),
        FButton(
          key: const ValueKey('feast-submit'),
          onPress: ready && !saving.value ? () => unawaited(submit()) : null,
          child: Text(switch (action) {
            FeastFormAction.planTheFeast => 'Plan the feast',
            FeastFormAction.planAgain => 'Plan again',
            FeastFormAction.done => 'Done',
          }),
        ),
        if (feast case final f?) ...[
          const SizedBox(height: 8),
          FButton(
            key: const ValueKey('feast-delete'),
            variant: FButtonVariant.ghost,
            onPress: () {
              // Its reads happen before its first await, while this sheet
              // is still up; the toast goes to the host.
              unawaited(removeFeastWithUndo(context, ref, f));
              Navigator.of(context).pop();
            },
            child: Text(
              'Delete the feast',
              style: ansiSans(size: 14, color: AnsiColors.gone),
            ),
          ),
        ],
      ],
    );
  }
}

/// `Friday 25 December`.
String _longDay(DateTime day) {
  const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${days[day.weekday - 1]} ${day.day} ${months[day.month - 1]}';
}

/// Eat at: the usual times, and `…` for a quarter-hour stepper.
class _EatAtPicker extends HookWidget {
  const _EatAtPicker({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final isPick = kFeastEatAtPicks.contains(value);
    final custom = useState(!isPick);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final pick in kFeastEatAtPicks)
              AnsiChip(
                mono: true,
                label: feastTimeLabel(pick),
                selected: !custom.value && pick == value,
                onTap: () {
                  custom.value = false;
                  onChanged(pick);
                },
              ),
            AnsiChip(
              mono: true,
              label: '…',
              selected: custom.value,
              onTap: () => custom.value = true,
            ),
          ],
        ),
        if (custom.value)
          Row(
            children: [
              FButton.icon(
                variant: FButtonVariant.ghost,
                onPress: value >= 15 ? () => onChanged(value - 15) : null,
                child: const Icon(FLucideIcons.minus, size: 16),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  feastTimeLabel(value),
                  textAlign: TextAlign.center,
                  style: ansiMono(size: 15, weight: FontWeight.w600),
                ),
              ),
              FButton.icon(
                variant: FButtonVariant.ghost,
                onPress: value + 15 < 24 * 60
                    ? () => onChanged(value + 15)
                    : null,
                child: const Icon(FLucideIcons.plus, size: 16),
              ),
            ],
          ),
      ],
    );
  }
}
