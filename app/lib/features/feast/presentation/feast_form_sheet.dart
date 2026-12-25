/// The feast's one form: *New feast* from a day's add line, *Edit* from the
/// feast's avatars. Everything the plan needs from the cook, asked once.
///
/// New: *Plan the feast* saves the feast to the Week and goes straight into
/// planning; grey until there's a name and two dishes. Edit: *Plan again*
/// when a change the plan depends on was made, else *Done*; a feast with no
/// plan yet reads *Plan the feast*. *Delete the feast* takes it off with the
/// undo toast.
///
/// Saving is a submit the server answers (`feast_save`): the feast and its
/// dishes are written there in one transaction, and nothing changes on the
/// device until it has them. A refusal is said under the button with the
/// cook's edits still in the form: Claude is planning the feast, the feast
/// is gone, or Ansi could not be reached. So the form does not save
/// offline.
///
/// While Claude is planning the feast, the form opens read-only under *Claude
/// is planning this feast* with *Stop planning*; only the name and the slot
/// stay editable, and it unlocks in place once the server says planning has
/// stopped. A save refused because Claude is planning locks it the same way.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_callout.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_spinner.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/claude_how_to.dart';
import '../../../shared/write.dart' show hostContextOf;
import '../../planning/domain/planning.dart';
import '../../planning/presentation/meal_fields.dart';
import '../../planning/presentation/recipe_picker_sheet.dart';
import '../../planning/presentation/week_view_models.dart';
import '../data/feast_providers.dart';
import '../domain/feast.dart';
import '../domain/feast_run.dart' show FeastUnreachable;
import '../domain/feast_saver.dart';
import 'feast_planning_controller.dart';
import 'feast_planning_view.dart' show FeastServerStrip;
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
      cooks: kFeastFewestCooks,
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
    // What the server said to the last save, under the button.
    final refusal = useState<String?>(null);
    // The server refused the save because Claude is planning the feast.
    final refusedPlanning = useState(false);
    // A new feast's id, kept across its retries so a lost answer makes one.
    final newId = useMemoized(() => const Uuid().v4());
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
    // The local run is a hint; while it says Claude is planning, the
    // server's read decides when the form unlocks.
    final hint = isNew
        ? null
        : ref.watch(feastRunBadgeProvider(feast!.id)).asData?.value;
    final hintGoing = (hint?.going ?? false) || refusedPlanning.value;
    final planning = hintGoing
        ? ref.watch(feastPlanningControllerProvider(feast!.id))
        : null;
    useEffect(() {
      if (hintGoing) {
        unawaited(
          ref.read(feastPlanningControllerProvider(feast!.id).notifier).open(),
        );
      }
      return null;
    }, [hintGoing]);
    final locked =
        planning != null && (feastPlanningGoing(planning.state) ?? true);
    Widget guarded(Widget child) => locked
        ? IgnorePointer(child: Opacity(opacity: 0.45, child: child))
        : child;
    final day = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + dayOfWeek,
    );

    void set(FeastDraft next) => draft.value = next;

    Future<void> submit() async {
      if (saving.value || !ready) return;
      if (action == FeastFormAction.planAgain &&
          !await sureToPlanAgain(context, ref, feast!.id)) {
        return;
      }
      if (!context.mounted || saving.value) return;
      saving.value = true;
      refusal.value = null;
      final host = hostContextOf(context);
      final saver = ref.read(feastSaverProvider);
      final id = feast?.id ?? newId;
      String? failed;
      var planningNow = false;
      try {
        await saver.save(
          feastId: id,
          weekStart: weekStart,
          dayOfWeek: dayOfWeek,
          draft: draft.value,
        );
      } on FeastSaveRefused catch (e) {
        failed = feastSaveRefusalLine(e.why);
        // Only a feast already on the Week can be being planned.
        planningNow = e.why == FeastSaveRefusal.planning && feast != null;
      } on FeastUnreachable {
        failed = feastSaveUnreachable;
      } on Object {
        failed = feastSaveFailed;
      }
      // The sheet closed meanwhile: what the server said has nowhere to go.
      if (!context.mounted) return;
      saving.value = false;
      if (failed != null) {
        refusal.value = failed;
        if (planningNow) refusedPlanning.value = true;
        return;
      }
      popIfCurrent<void>(context);
      if (action == FeastFormAction.done) return;
      // A *Plan* tap: the server decides whether anything starts.
      openClaudeDoor(
        host.context,
        () => openFeastPlanning(
          host.context,
          id,
          action == FeastFormAction.planAgain
              ? FeastPlanIntent.planAgain
              : FeastPlanIntent.plan,
        ),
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
        if (planning != null) FeastServerStrip(planning.strip),
        if (locked) ...[
          const SizedBox(height: 12),
          const AnsiCallout(
            key: ValueKey('feast-form-locked'),
            tone: AnsiTone.caution,
            icon: FLucideIcons.lock,
            body: 'Claude is planning this feast. Stop planning to change it.',
          ),
          const SizedBox(height: 8),
          FeastStopButton(feastId: feast!.id),
        ],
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
        guarded(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              _Count(
                label: 'Guests',
                keyName: 'guests',
                value: d.guests,
                min: 0,
                max: 99,
                onChanged: (n) => set(draft.value.copyWith(guests: n)),
              ),
              const SizedBox(height: 8),
              // A count, nobody named: its one use is the cap on hands-on
              // jobs at once, and whoever is free takes the next one.
              _Count(
                label: 'Cooks',
                keyName: 'cooks',
                value: d.cooks,
                min: kFeastFewestCooks,
                max: kFeastMostCooks,
                onChanged: (n) => set(draft.value.copyWith(cooks: n)),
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
                            scaleToRecipeId:
                                now.scaleToRecipeId == dish.recipeId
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
                    const Icon(
                      FLucideIcons.plus,
                      size: 12,
                      color: AnsiColors.herb,
                    ),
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
                    if (dish.servingsBase != null)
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
            ],
          ),
        ),
        for (final dish in d.withoutServings) ...[
          const SizedBox(height: 12),
          AnsiCallout(
            key: ValueKey('feast-no-servings-${dish.recipeId}'),
            tone: AnsiTone.caution,
            icon: FLucideIcons.flag,
            body: feastNeedsServings(dish.title),
          ),
        ],
        const SizedBox(height: 18),
        FButton(
          key: const ValueKey('feast-submit'),
          onPress: ready && !saving.value ? () => unawaited(submit()) : null,
          prefix: saving.value
              ? const AnsiSpinner(size: FCircularProgressSizeVariant.xs)
              : null,
          child: Text(switch (action) {
            FeastFormAction.planTheFeast => 'Plan the feast',
            FeastFormAction.planAgain => 'Plan again',
            FeastFormAction.done => 'Done',
          }),
        ),
        if (refusal.value case final line?) ...[
          const SizedBox(height: 8),
          Text(
            line,
            key: const ValueKey('feast-save-refused'),
            style: ansiSans(size: 13, color: AnsiColors.cautionInk),
          ),
        ],
        if (feast case final f?) ...[
          const SizedBox(height: 8),
          FButton(
            key: const ValueKey('feast-delete'),
            variant: FButtonVariant.ghost,
            // While Claude plans it, the feast stays on the Week.
            onPress: locked
                ? null
                : () {
                    // Its reads happen before its first await, while this
                    // sheet is still up; the toast goes to the host.
                    unawaited(removeFeastWithUndo(context, ref, f));
                    Navigator.of(context).pop();
                  },
            child: Text(
              'Delete the feast',
              style: ansiSans(
                size: 14,
                color: locked ? AnsiColors.muted : AnsiColors.gone,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A count the form asks for, `Guests  −  2  +`: its name on the left, the
/// stepper on the right, as the kitchen's counts are.
class _Count extends StatelessWidget {
  const _Count({
    required this.label,
    required this.keyName,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;

  /// Names the keys: `feast-<keyName>`, `-less` and `-more`.
  final String keyName;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label, style: ansiSans(size: 15))),
      FButton.icon(
        key: ValueKey('feast-$keyName-less'),
        variant: FButtonVariant.ghost,
        onPress: value > min ? () => onChanged(value - 1) : null,
        child: const Icon(FLucideIcons.minus, size: 16),
      ),
      SizedBox(
        width: 40,
        child: Text(
          '$value',
          key: ValueKey('feast-$keyName'),
          textAlign: TextAlign.center,
          style: ansiMono(size: 15, weight: FontWeight.w600),
        ),
      ),
      FButton.icon(
        key: ValueKey('feast-$keyName-more'),
        variant: FButtonVariant.ghost,
        onPress: value < max ? () => onChanged(value + 1) : null,
        child: const Icon(FLucideIcons.plus, size: 16),
      ),
    ],
  );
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

/// Said under the button when the server could not be reached.
const feastSaveUnreachable = 'Couldn’t reach Ansi. Your edits are still here.';

/// Said under the button when the save failed some other way.
const feastSaveFailed = 'Ansi couldn’t save this. Your edits are still here.';

/// What the form says under its button when the server refused [why].
String feastSaveRefusalLine(FeastSaveRefusal why) => switch (why) {
  FeastSaveRefusal.planning =>
    'Claude is planning this feast, so it wasn’t saved. Your edits are '
        'still here.',
  FeastSaveRefusal.gone => 'This feast isn’t on the Week any more.',
  FeastSaveRefusal.other => feastSaveFailed,
};
