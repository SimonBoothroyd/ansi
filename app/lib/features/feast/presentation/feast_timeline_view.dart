/// The plan's page: what you cook from, read three ways ([FeastReading]).
///
/// It opens on *Steps*, every job in full with its amounts
/// ([FeastStepsList]); *Ingredients* is what to get out
/// ([FeastIngredientsList]); *Timeline* is the day at a glance, in lanes.
///
/// On a wide screen (frame A) it fills the window: the app's rail steps
/// aside, *‹ Week* is the way back, the feast and the Timers sit on the
/// left, and a lane per dish, holding everything that dish needs, runs down
/// the rest, beside the oven's temperature strip. On a phone
/// (frame C) it is the whole plan in one column, the same on every phone,
/// with the kitchen's timers as thin bars beside it and the next thing out
/// at the foot. Nobody is named: whoever is free takes the next job.
///
/// It draws the saved plan with everything the kitchen has done replayed over
/// it ([FeastDay]), against the clock. On the feast's day the kitchen's one
/// Now card leads it, *It's in* and *It's out* start and end what cooks, a
/// tap on a job for hands ticks it off, and opening it rings those timers on
/// this device ([FeastOnTheDay]). A tap that moves dinner says so in one line
/// with *Undo* ([FeastSaidLine]). *Edit*, on any day, is the plan as cards to
/// drag and change ([FeastEditView]). A plan kept with its clashes, or moved
/// into new ones, shows them in amber; a plan the feast has moved on from
/// shows *plan again*.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/text/curl_quotes.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/week_shape.dart' show isoDateOf;
import '../../../core/words.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_callout.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_layout.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_spinner.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/guarded_navigation.dart';
import '../../account/data/household_providers.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../push/presentation/ring_here.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import '../domain/feast.dart';
import '../domain/feast_check.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_ingredients.dart';
import '../domain/feast_live.dart';
import '../domain/feast_now.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_recipe_payload.dart' show feastDishSlug;
import '../domain/feast_repository.dart';
import '../domain/feast_steps.dart';
import '../domain/feast_timeline.dart';
import '../domain/home_kitchen.dart';
import 'feast_dish_palette.dart';
import 'feast_edit_view.dart';
import 'feast_hands.dart';
import 'feast_ingredients_list.dart';
import 'feast_now_card.dart';
import 'feast_on_the_day.dart';
import 'feast_planning_controller.dart';
import 'feast_planning_view.dart' show FeastServerStrip, feastPlanningName;
import 'feast_steps_list.dart';
import 'feast_timeline_lanes.dart';
import 'feast_timers_list.dart';
import 'feast_view_models.dart';
import 'feast_week_row.dart';

/// Where the timeline's back goes when nothing is under it.
const _home = '/week';

class FeastTimelineView extends ConsumerWidget {
  const FeastTimelineView({required this.feastId, super.key});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feastRead = ref.watch(feastByIdProvider(feastId));
    final recordRead = ref.watch(feastPlanRecordProvider(feastId));
    final feast = feastRead.asData?.value;
    final record = recordRead.asData?.value;
    if (!feastRead.hasValue || !recordRead.hasValue) {
      return const _Bare(title: 'Feast');
    }
    // The feast or its plan is not on this device: that means *not here
    // yet* until the server says otherwise.
    if (feast == null || record == null || !record.hasPlan) {
      return _Missing(
        feastId: feastId,
        feast: feast,
        past: feast?.day.isBefore(ref.watch(todayProvider)) ?? false,
      );
    }
    final kitchen = ref.watch(feastLiveProvider(feastId)).asData?.value;
    final live = kitchen ?? FeastLive.none;
    final read = _ReadPlan.of(feast.day, record, live);
    if (read == null) {
      return _Bare(
        title: feast.name,
        child: Text(
          'This plan can’t be read by this version of Ansi.',
          style: ansiSans(size: 14, color: AnsiColors.muted),
        ),
      );
    }
    final past = feast.day.isBefore(ref.watch(todayProvider));
    final outOfDate =
        !past &&
        ref.watch(feastStandingProvider(feastId)) ==
            FeastStanding.changedElsewhere;
    final cooked = ref.watch(feastCookedProvider(feastId));
    final page = _Page(
      feast: feast,
      read: read,
      arrived: kitchen != null,
      outOfDate: outOfDate,
      ingredients: cooked == null
          ? null
          : FeastIngredients.of(read.day.setup, read.day.plan, cooked),
      recipeIds: {
        for (final r in cooked?.recipes ?? const <Recipe>[])
          feastDishSlug(r.title): r.id,
      },
      servings: cooked?.servings,
    );
    return AnsiLayout.of(context) == AnsiLayout.expanded
        ? _WideTimeline(page: page)
        : _PhoneTimeline(page: page);
  }
}

/// What clashes: the checker's sentences, and the tasks they name.
typedef _Clashing = ({List<String> said, Set<String> tasks});

/// A saved plan as the kitchen has it, read against the setup it was checked
/// against, and the clashes it was kept with.
class _ReadPlan {
  const _ReadPlan({
    required this.day,
    required this.timeline,
    required this.kept,
  });

  /// Null when the plan or its setup does not read.
  static _ReadPlan? of(DateTime on, FeastPlanRecord record, FeastLive live) {
    final FeastDay day;
    try {
      day = FeastDay.of(
        day: on,
        setup: record.setup,
        plan: record.plan,
        live: live,
      );
    } on FormatException {
      return null;
    }
    final said = <String>[];
    final tasks = <String>{};
    for (final c in record.clashes ?? const <Map<String, Object?>>[]) {
      if (c['message'] case final String m) said.add(m);
      if (c['tasks'] case final List<Object?> ids) {
        tasks.addAll(ids.whereType<String>());
      }
    }
    return _ReadPlan(
      day: day,
      timeline: FeastTimeline.of(day.setup, day.plan),
      kept: (said: said, tasks: tasks),
    );
  }

  /// The plan as the kitchen has it now.
  final FeastDay day;
  final FeastTimeline timeline;

  /// The clashes the cook chose to keep.
  final _Clashing kept;

  FeastLive get live => day.live;

  /// What still clashes at [now] (null on any day but the feast's): the
  /// clashes kept, or, once the kitchen has moved the plan, what that leaves
  /// clashing among the steps still to start. It is shown, never fixed: a
  /// tap never replans.
  _Clashing clashesAt(FeastKitchenNow? now) {
    if (live.nudges.isEmpty &&
        live.extended.isEmpty &&
        live.starts.isEmpty &&
        live.edits.isEmpty) {
      return kept;
    }
    final left = [
      for (final v in feastClashesLeft(
        day.setup,
        day.plan,
        done: {
          for (final t in day.plan.tasks)
            if (live.isTicked(t.id) || (now?.isDone(t) ?? false)) t.id,
        },
      ))
        // Two things already in are how it is, not something to sort out.
        if (!v.taskIds.every(live.isStarted)) v,
    ];
    return (
      said: [for (final v in left) v.message],
      tasks: {for (final v in left) ...v.taskIds},
    );
  }
}

/// What both forms draw from.
class _Page {
  const _Page({
    required this.feast,
    required this.read,
    required this.arrived,
    required this.outOfDate,
    required this.ingredients,
    required this.recipeIds,
    required this.servings,
  });

  final Feast feast;
  final _ReadPlan read;

  /// What the kitchen has done has been read, so where it is is known.
  final bool arrived;

  /// The feast changed outside its form since this plan was made.
  final bool outOfDate;

  /// What the jobs need, or null while the recipes are still being read.
  final FeastIngredients? ingredients;

  /// The dishes' recipes by the plan's name for each, and the servings they
  /// are cooked for; empty while they are being read.
  final Map<String, String> recipeIds;
  final double? servings;

  FeastTimeline get timeline => read.timeline;

  FeastDay get day => read.day;

  /// What the lanes mark at [now]: on the feast's day a tap ticks a job for
  /// hands, or opens what cooks for its buttons.
  FeastTimelineMarks marks(
    BuildContext context,
    FeastKitchenNow? now,
    FeastHands? hands,
  ) => FeastTimelineMarks(
    now: now?.now,
    clashes: read.clashesAt(now).tasks,
    ticked: day.live.ticks.keys.toSet(),
    started: day.live.starts.keys.toSet(),
    onTap: now == null || hands == null
        ? null
        : (task) {
            final steps = [
              for (final s in feastSteps(day.plan))
                if (s.task.id == task.id) s,
            ];
            final only = steps.first;
            if (only.kind != FeastStepKind.hands) {
              unawaited(_showSteps(context, feast.id, task.id, hands.said));
            } else if (feastStepState(only, now) == FeastStepState.done) {
              hands.undo(only);
            } else {
              hands.act(only);
            }
          },
  );

  /// Opens [dish]'s recipe as the feast cooks it, at method step [step] when
  /// there is one; null when the dish's recipe is not here.
  VoidCallback? openRecipe(BuildContext context, String dish, [int? step]) {
    final id = recipeIds[dish];
    if (id == null) return null;
    return () => context.pushOnce(
      recipePageRoute(
        id,
        weekKey: isoDateOf(feast.weekStart),
        servings: servings,
        step: step,
      ),
    );
  }
}

/// The steps of the block tapped on the *Timeline*, with their buttons.
Future<void> _showSteps(
  BuildContext context,
  String feastId,
  String taskId,
  ValueNotifier<FeastSaid?> said,
) => showAnsiSheet<void>(
  context: context,
  builder: (_) => _BlockSheet(feastId: feastId, taskId: taskId, said: said),
);

class _BlockSheet extends HookConsumerWidget {
  const _BlockSheet({
    required this.feastId,
    required this.taskId,
    required this.said,
  });

  final String feastId;
  final String taskId;
  final ValueNotifier<FeastSaid?> said;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = ref.watch(feastByIdProvider(feastId)).asData?.value;
    final record = ref.watch(feastPlanRecordProvider(feastId)).asData?.value;
    final live =
        ref.watch(feastLiveProvider(feastId)).asData?.value ?? FeastLive.none;
    final at = useFeastClock(
      ref,
      feast?.day ?? DateTime(0),
      every: const Duration(seconds: 30),
    );
    final read = feast == null || record == null || !record.hasPlan
        ? null
        : _ReadPlan.of(feast.day, record, live);
    if (read == null || at == null) return const SizedBox.shrink();
    final hands = FeastHands(
      context: context,
      ref: ref,
      feastId: feastId,
      day: read.day,
      said: said,
    );
    return AnsiSheetShell(
      title: read.timeline.dishTitle(
        read.day.plan.taskById(taskId)?.dish ?? '',
      ),
      centerTitle: false,
      dismiss: AnsiSheetDismiss.close,
      scrollable: true,
      children: [
        for (final s in feastSteps(read.day.plan))
          if (s.task.id == taskId)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FeastStepRow(
                key: ValueKey('feast-block-${s.id}'),
                step: s,
                timeline: read.timeline,
                day: read.day,
                now: read.day.at(at),
                hands: hands,
                place: read.timeline.placeOf(
                  s.task,
                  kitchen: ref.watch(homeKitchenProvider).asData?.value,
                ),
                needs: const [],
                wide: false,
              ),
            ),
      ],
    );
  }
}

/// The Now card on the feast's day; with [after], the soft *After that* card
/// under it.
class _Live extends ConsumerWidget {
  const _Live({
    required this.page,
    required this.now,
    required this.hands,
    this.after = false,
  });

  final _Page page;
  final FeastKitchenNow now;
  final FeastHands hands;
  final bool after;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Wherever the Now card shows, the feast is under way on this device:
    // what is in rings here and the steps prompt, the page closed or not.
    // Armed from the clock's own reading, as the card is.
    ref.watch(feastOnTheDayProvider(page.feast.id));
    final card = feastNow(now, ticked: now.live.ticksOn(page.feast.day));
    final kitchen = ref.watch(homeKitchenProvider).asData?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeastNowCardView(
          card: card,
          now: now.now,
          serveAt: page.timeline.serveAt,
          place: switch (card.act) {
            null => null,
            final step => page.timeline.placeOf(step.task, kitchen: kitchen),
          },
          hands: hands,
          whole: after,
        ),
        if (after)
          if (card.after case final a?) ...[
            const SizedBox(height: 10),
            FeastAfterCard(after: a, then: card.afterNext),
          ],
      ],
    );
  }
}

class _PlanAgainMark extends ConsumerWidget {
  const _PlanAgainMark({required this.feastId});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AnsiTap(
    key: const ValueKey('feast-timeline-plan-again'),
    onTap: () => unawaited(planFeastAgain(context, ref, feastId)),
    radius: AnsiRadii.pill,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AnsiColors.caution,
        border: Border.all(color: AnsiColors.cautionLine),
        borderRadius: BorderRadius.circular(AnsiRadii.pill),
      ),
      child: Text(
        'plan again',
        style: ansiMono(size: 10.5, color: AnsiColors.cautionInk),
      ),
    ),
  );
}

/// The clashes a plan was kept with, one amber note each, every sentence in
/// full. The checker's straight quotes are curled here, for the eye only.
class _Clashes extends StatelessWidget {
  const _Clashes({required this.clashes});

  final List<String> clashes;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('feast-timeline-clashes'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in clashes.indexed) ...[
        if (i > 0) const SizedBox(height: 7),
        AnsiCallout(
          tone: AnsiTone.caution,
          icon: FLucideIcons.triangleAlert,
          body: curlQuotes(c),
        ),
      ],
    ],
  );
}

/// The phone's clashes, above the lane: one is said in full; more are a
/// count whose *See them* opens every one in a sheet. Never a box that cuts a
/// sentence off.
class _PhoneClashes extends StatelessWidget {
  const _PhoneClashes({required this.clashes});

  final List<String> clashes;

  @override
  Widget build(BuildContext context) {
    if (clashes.length == 1) return _Clashes(clashes: clashes);
    final n = clashes.length;
    return AnsiCallout(
      key: const ValueKey('feast-timeline-clash-count'),
      tone: AnsiTone.caution,
      icon: FLucideIcons.triangleAlert,
      body: '$n ${plural(n, 'thing')} still clash in this plan.',
      action: 'See them',
      onAction: () => unawaited(
        showAnsiSheet<void>(
          context: context,
          builder: (context) => AnsiSheetShell(
            title: 'What still clashes',
            centerTitle: false,
            dismiss: AnsiSheetDismiss.close,
            scrollable: true,
            children: [_Clashes(clashes: clashes)],
          ),
        ),
      ),
    );
  }
}

/// The page with no timeline: a feast not planned yet, or a plan this
/// build cannot read.
class _Bare extends StatelessWidget {
  const _Bare({required this.title, this.child});

  final String title;
  final Widget? child;

  @override
  Widget build(BuildContext context) => FScaffold(
    childPad: false,
    header: FHeader.nested(
      title: Text(title, style: ansiHeaderTitle()),
      prefixes: [
        FHeaderAction.back(onPress: () => ansiBack(context, home: _home)),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 32),
      child: child ?? const SizedBox.shrink(),
    ),
  );
}

/// The feast or its plan is missing on this device: the server's read says
/// which of *Fetching your plan…*, *Being planned*, *No plan yet* and
/// *isn't on the Week any more* is true.
class _Missing extends HookConsumerWidget {
  const _Missing({
    required this.feastId,
    required this.feast,
    this.past = false,
  });

  final String feastId;

  /// Null while it is not on this device.
  final Feast? feast;
  final bool past;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = feastPlanningControllerProvider(feastId);
    final screen = ref.watch(provider);
    useEffect(() {
      unawaited(ref.read(provider.notifier).open());
      return null;
    }, const []);
    final state = screen.state;
    Widget said(String heading, {String? body, Widget? action}) => Column(
      children: [
        Text(
          heading,
          textAlign: TextAlign.center,
          style: ansiSerif(size: AnsiType.heading),
        ),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: ansiMono(size: 11.5, color: AnsiColors.muted),
          ),
        ],
        if (action != null) ...[const SizedBox(height: 14), action],
      ],
    );
    final openPlanning = FButton(
      key: const ValueKey('feast-open-planning'),
      onPress: () => openFeastPlanning(context, feastId, FeastPlanIntent.show),
      child: const Text('Open planning'),
    );
    final (Widget body, bool strip) = switch (state) {
      FeastPlanningOpening() ||
      FeastPlanningCatchingUp() ||
      FeastPlanningKitchen() => (
        said('Catching up with Ansi…', action: const AnsiSpinner()),
        false,
      ),
      FeastPlanningUnreachable() => (
        said(
          'Can’t check for a plan offline.',
          body: 'This page carries on when the phone is back online.',
        ),
        false,
      ),
      FeastPlanningGone() => (
        said(
          'This feast isn’t on the Week any more.',
          body: 'It was taken off, here or on another phone.',
        ),
        false,
      ),
      FeastPlanningReady(:final plannedAt) => (
        said(
          'Fetching your plan…',
          body: plannedAt == null
              ? 'It’s on its way to this phone.'
              : 'Planned at ${_clockOf(plannedAt)}. It’s on its way to this '
                    'phone.',
          action: const AnsiSpinner(),
        ),
        true,
      ),
      FeastPlanningRecipes() || FeastPlanningTimings() => (
        said('Being planned.', action: openPlanning),
        true,
      ),
      FeastPlanningNotPlanned() || FeastPlanningPast() => (
        said(
          'No plan yet.',
          action: past || feast == null
              ? null
              : FButton(
                  key: const ValueKey('feast-timeline-plan'),
                  onPress: () =>
                      openFeastPlanning(context, feastId, FeastPlanIntent.plan),
                  child: const Text('Plan the feast'),
                ),
        ),
        false,
      ),
      FeastPlanningNotQuite() ||
      FeastPlanningStopped() ||
      FeastPlanningFailed() => (
        said('No plan yet.', action: openPlanning),
        false,
      ),
    };
    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(
          feast?.name ?? feastPlanningName(state) ?? 'Feast',
          style: ansiHeaderTitle(),
        ),
        prefixes: [
          FHeaderAction.back(onPress: () => ansiBack(context, home: _home)),
        ],
      ),
      child: Column(
        children: [
          if (strip) FeastServerStrip(screen.strip),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 40, 20, 32),
            child: body,
          ),
        ],
      ),
    );
  }

  static String _clockOf(DateTime at) {
    final local = at.toLocal();
    return formatClock(local.hour * 60 + local.minute);
  }
}

/// The three ways the page reads one plan.
enum FeastReading {
  steps('Steps'),
  ingredients('Ingredients'),
  timeline('Timeline');

  const FeastReading(this.label);

  final String label;
}

/// *Steps · Ingredients · Timeline*, over the plan, and *Edit* at the right:
/// a pencil on a phone, where the word does not fit.
class _ReadingSwitch extends StatelessWidget {
  const _ReadingSwitch({
    required this.reading,
    required this.onEdit,
    this.wide = false,
  });

  final ValueNotifier<FeastReading> reading;
  final VoidCallback onEdit;
  final bool wide;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: _chips()),
      const SizedBox(width: 6),
      FTappable(
        key: const ValueKey('feast-edit-open'),
        semanticsLabel: 'Edit plan',
        onPress: onEdit,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
          padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 0),
          decoration: BoxDecoration(
            color: AnsiColors.surface,
            border: Border.all(color: AnsiColors.line),
            borderRadius: BorderRadius.circular(AnsiRadii.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                FLucideIcons.pencil,
                size: 16,
                color: AnsiColors.herbDeep,
              ),
              if (wide) ...[
                const SizedBox(width: 7),
                Text(
                  'Edit',
                  style: ansiSans(
                    size: 14,
                    weight: FontWeight.w500,
                    color: AnsiColors.herbDeep,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  );

  Widget _chips() => Wrap(
    spacing: 8,
    runSpacing: 6,
    children: [
      for (final r in FeastReading.values)
        AnsiChip(
          key: ValueKey('feast-view-${r.name}'),
          label: r.label,
          selected: reading.value == r,
          tone: AnsiChipTone.ink,
          onTap: () => reading.value = r,
        ),
    ],
  );
}

/// The plan's scroll. On the feast's day it opens where the kitchen is, at
/// whatever [builder] puts the key on; on any other day, at its top.
class _PlanScroll extends HookWidget {
  const _PlanScroll({
    required this.today,
    required this.padding,
    required this.builder,
    super.key,
  });

  final bool today;
  final EdgeInsets padding;
  final Widget Function(GlobalKey openAt) builder;

  @override
  Widget build(BuildContext context) {
    final openAt = useMemoized(GlobalKey.new);
    useEffect(() {
      if (!today) return null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = openAt.currentContext;
        if (at == null || !at.mounted) return;
        Scrollable.ensureVisible(at, alignment: 0.25);
      });
      return null;
    }, [today]);
    return SingleChildScrollView(
      key: const ValueKey('feast-timeline-scroll'),
      padding: padding,
      child: builder(openAt),
    );
  }
}

/// *Steps* or *Ingredients*, in either form of the page.
class _Reading extends StatelessWidget {
  const _Reading({
    required this.page,
    required this.reading,
    required this.now,
    required this.hands,
    required this.keyOf,
    required this.gotOut,
    required this.openAt,
    required this.wide,
    this.kitchen,
  });

  final _Page page;
  final FeastReading reading;
  final FeastKitchenNow? now;
  final FeastHands? hands;
  final Key Function(String stepId) keyOf;
  final ValueNotifier<Set<String>> gotOut;
  final GlobalKey openAt;
  final bool wide;
  final HomeKitchen? kitchen;

  @override
  Widget build(BuildContext context) {
    if (reading == FeastReading.steps) {
      return FeastStepsList(
        key: const ValueKey('feast-steps'),
        timeline: page.timeline,
        ingredients: page.ingredients ?? FeastIngredients.none,
        day: page.day,
        now: now,
        hands: hands,
        clashes: page.read.clashesAt(now).tasks,
        keyOf: keyOf,
        onRecipe: (t) => page.openRecipe(context, t.dish, feastStepOf(t)),
        kitchen: kitchen,
        openAt: openAt,
        wide: wide,
      );
    }
    final ingredients = page.ingredients;
    if (ingredients == null || ingredients.all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text(
          ingredients == null
              ? 'Reading the recipes…'
              : 'These recipes list no ingredients.',
          style: ansiSans(size: 14, color: AnsiColors.muted),
        ),
      );
    }
    return FeastIngredientsList(
      key: const ValueKey('feast-ingredients'),
      timeline: page.timeline,
      ingredients: ingredients,
      gotOut: gotOut.value,
      onTap: (id) => gotOut.value = gotOut.value.contains(id)
          ? ({...gotOut.value}..remove(id))
          : {...gotOut.value, id},
      wide: wide,
    );
  }
}

/// What both forms hold while they are open.
class _Held {
  const _Held({
    required this.reading,
    required this.gotOut,
    required this.editing,
    required this.said,
    required this.now,
    required this.hands,
    required this.keyOf,
    required this.goTo,
  });

  final ValueNotifier<FeastReading> reading;
  final ValueNotifier<Set<String>> gotOut;
  final ValueNotifier<bool> editing;

  /// The line under the last tap that moved dinner.
  final ValueNotifier<FeastSaid?> said;

  /// The kitchen now, and what taps do; null on any day but the feast's.
  final FeastKitchenNow? now;
  final FeastHands? hands;

  final GlobalKey Function(String stepId) keyOf;

  /// Shows a step of *Steps*, wherever the page is.
  final void Function(String stepId) goTo;
}

_Held _useHeld(BuildContext context, WidgetRef ref, _Page page) {
  final at = useFeastClock(
    ref,
    page.feast.day,
    every: const Duration(seconds: 30),
  );
  final reading = useState(FeastReading.steps);
  final gotOut = useState(const <String>{});
  final editing = useState(false);
  final said = useState<FeastSaid?>(null);
  final keys = useRef(<String, GlobalKey>{});
  GlobalKey keyOf(String id) => keys.value[id] ??= GlobalKey();

  void goTo(String id) {
    void show() {
      final row = keys.value[id]?.currentContext;
      if (row == null || !row.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          row,
          alignment: 0.25,
          duration: const Duration(milliseconds: 250),
        ),
      );
    }

    if (reading.value == FeastReading.steps) return show();
    reading.value = FeastReading.steps;
    // After the list is there, and has opened where the kitchen is.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => WidgetsBinding.instance.addPostFrameCallback((_) => show()),
    );
  }

  return _Held(
    reading: reading,
    gotOut: gotOut,
    editing: editing,
    said: said,
    now: at == null ? null : page.day.at(at),
    hands: at == null
        ? null
        : FeastHands(
            context: context,
            ref: ref,
            feastId: page.feast.id,
            day: page.day,
            said: said,
          ),
    keyOf: keyOf,
    goTo: goTo,
  );
}

/// *Edit plan*'s way out: the word, and the system's back.
class _DoneEditing extends StatelessWidget {
  const _DoneEditing({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => FTappable(
    key: const ValueKey('feast-edit-done'),
    behavior: HitTestBehavior.opaque,
    semanticsLabel: 'Done editing',
    onPress: onDone,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
      child: Text(
        'Done',
        style: ansiSans(
          size: 15,
          weight: FontWeight.w600,
          color: AnsiColors.herbDeep,
        ),
      ),
    ),
  );
}

/// Frame A: full screen, the feast and its Timers on the left, the lanes on
/// the right.
class _WideTimeline extends HookConsumerWidget {
  const _WideTimeline({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = page.feast;
    final timeline = page.timeline;
    final held = _useHeld(context, ref, page);
    final now = held.now;
    final reading = held.reading;
    final clashes = page.read.clashesAt(now).said;
    final shape = ref.watch(weekShapeProvider);
    final kitchen = ref.watch(homeKitchenProvider).asData?.value;
    final dishes = timeline.setup.dishes.length;
    final cooks = timeline.setup.cooks;
    final meta = ansiSans(size: 12.5, color: AnsiColors.muted);

    final side = ListView(
      key: const ValueKey('feast-timeline-side'),
      padding: const EdgeInsets.fromLTRB(22, 22, 20, 20),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AnsiTap(
            key: const ValueKey('feast-timeline-back'),
            onTap: () => ansiBack(context, home: _home),
            semanticsLabel: 'Back to the Week',
            radius: 6,
            padding: const EdgeInsets.fromLTRB(0, 4, 6, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  FLucideIcons.chevronLeft,
                  size: 15,
                  color: AnsiColors.herbDeep,
                ),
                const SizedBox(width: 4),
                Text(
                  'Week',
                  style: ansiSans(size: 12.5, color: AnsiColors.herbDeep),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${shape.labelFull(feast.dayOfWeek)} ${formatDayMonth(feast.day)}'
                  ' · ${feast.mealSlot.toLowerCase()}'
              .toUpperCase(),
          style: ansiMono(size: 10, color: AnsiColors.herb, letterSpacing: 1.6),
        ),
        const SizedBox(height: 5),
        Text(
          feast.name,
          style: ansiSerif(size: AnsiType.display, weight: FontWeight.w500),
        ),
        const SizedBox(height: 7),
        Text.rich(
          TextSpan(
            style: meta,
            children: [
              TextSpan(
                text:
                    '$dishes ${plural(dishes, 'dish', plural: 'dishes')}'
                    ' · $cooks ${plural(cooks, 'cook')} · eat at ',
              ),
              TextSpan(
                text: formatClock(timeline.serveAt),
                style: meta.copyWith(
                  color: AnsiColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (page.outOfDate) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _PlanAgainMark(feastId: feast.id),
          ),
        ],
        if (now != null) ...[
          const SizedBox(height: 16),
          _Live(page: page, now: now, hands: held.hands!, after: true),
        ],
        if (clashes.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Clashes(clashes: clashes),
        ],
        const SizedBox(height: 18),
        FeastDishKey(
          timeline: timeline,
          onOpen: (dish) => page.openRecipe(context, dish),
        ),
        if (timeline.timers.isNotEmpty) ...[
          const SizedBox(height: 18),
          FeastTimersHeading(day: page.day),
          const SizedBox(height: 2),
          FeastTimersList(
            timeline: timeline,
            day: page.day,
            onStep: held.editing.value ? null : held.goTo,
          ),
          const AlsoRingingLine(),
          // This tablet's own switch: a browser asks from its tap.
          const RingHereRow(divided: false),
        ],
      ],
    );

    return FScaffold(
      childPad: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 300,
            decoration: const BoxDecoration(
              color: AnsiColors.surface,
              border: Border(right: BorderSide(color: AnsiColors.line)),
            ),
            child: side,
          ),
          Expanded(
            child: ColoredBox(
              color: AnsiColors.paper,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                child: held.editing.value
                    ? _editing(held, kitchen)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ReadingSwitch(
                            reading: reading,
                            onEdit: () => held.editing.value = true,
                            wide: true,
                          ),
                          const SizedBox(height: 12),
                          FeastSaidLine(
                            said: held.said,
                            now: now?.now,
                            gap: const EdgeInsets.only(bottom: 10),
                          ),
                          if (reading.value == FeastReading.timeline) ...[
                            FeastWideHeads(timeline: timeline),
                            const SizedBox(height: 8),
                          ],
                          Expanded(
                            child: _PlanScroll(
                              key: ValueKey(reading.value),
                              today: now != null && page.arrived,
                              padding: const EdgeInsets.fromLTRB(2, 2, 2, 24),
                              builder: (openAt) =>
                                  reading.value == FeastReading.timeline
                                  ? FeastWideCanvas(
                                      key: const ValueKey('feast-timeline'),
                                      timeline: timeline,
                                      marks: page.marks(
                                        context,
                                        now,
                                        held.hands,
                                      ),
                                      kitchen: kitchen,
                                      nowKey: openAt,
                                    )
                                  : _Reading(
                                      page: page,
                                      reading: reading.value,
                                      now: now,
                                      hands: held.hands,
                                      keyOf: held.keyOf,
                                      gotOut: held.gotOut,
                                      openAt: openAt,
                                      kitchen: kitchen,
                                      wide: true,
                                    ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _editing(_Held held, HomeKitchen? kitchen) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) held.editing.value = false;
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Edit plan', style: ansiHeaderTitle())),
            _DoneEditing(onDone: () => held.editing.value = false),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: FeastEditView(
            feastId: page.feast.id,
            day: page.day,
            ingredients: page.ingredients ?? FeastIngredients.none,
            kitchen: kitchen,
            wide: true,
          ),
        ),
      ],
    ),
  );
}

/// Frame C: the Now card, then the plan down the phone, and the next timer.
/// Its *Timeline* is every job in one column beside the kitchen's timers.
class _PhoneTimeline extends HookConsumerWidget {
  const _PhoneTimeline({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = page.feast;
    final timeline = page.timeline;
    final held = _useHeld(context, ref, page);
    final now = held.now;
    final reading = held.reading;
    final clashes = page.read.clashesAt(now).said;
    final kitchen = ref.watch(homeKitchenProvider).asData?.value;

    if (held.editing.value) {
      void done() => held.editing.value = false;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) done();
        },
        child: FScaffold(
          childPad: false,
          header: FHeader.nested(
            title: Text('Edit plan', style: ansiHeaderTitle()),
            prefixes: [_ServingPill(serveAt: timeline.serveAt)],
            suffixes: [_DoneEditing(onDone: done)],
          ),
          child: FeastEditView(
            feastId: feast.id,
            day: page.day,
            ingredients: page.ingredients ?? FeastIngredients.none,
            kitchen: kitchen,
          ),
        ),
      );
    }

    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(feast.name, style: ansiHeaderTitle()),
        prefixes: [
          FHeaderAction.back(onPress: () => ansiBack(context, home: _home)),
        ],
        suffixes: [
          if (page.outOfDate) ...[
            _PlanAgainMark(feastId: feast.id),
            const SizedBox(width: 6),
          ],
          _ServingPill(serveAt: timeline.serveAt),
          const SizedBox(width: 4),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (now != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: _Live(page: page, now: now, hands: held.hands!),
            ),
          FeastSaidLine(
            said: held.said,
            now: now?.now,
            gap: const EdgeInsets.fromLTRB(16, 6, 16, 2),
          ),
          if (clashes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: _PhoneClashes(clashes: clashes),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: _ReadingSwitch(
              reading: reading,
              onEdit: () => held.editing.value = true,
            ),
          ),
          if (reading.value == FeastReading.timeline)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'COMING UP',
                    style: ansiMono(
                      size: 10,
                      color: AnsiColors.muted,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const Spacer(),
                  FeastRailHeads(timeline: timeline),
                ],
              ),
            ),
          Expanded(
            child: _PlanScroll(
              key: ValueKey(reading.value),
              today: now != null && page.arrived,
              padding: reading.value == FeastReading.timeline
                  ? const EdgeInsets.fromLTRB(20, 0, 20, 12)
                  : const EdgeInsets.fromLTRB(16, 2, 16, 20),
              builder: (openAt) => reading.value == FeastReading.timeline
                  ? FeastPhoneCanvas(
                      key: const ValueKey('feast-timeline'),
                      timeline: timeline,
                      marks: page.marks(context, now, held.hands),
                      nowKey: openAt,
                    )
                  : _Reading(
                      page: page,
                      reading: reading.value,
                      now: now,
                      hands: held.hands,
                      keyOf: held.keyOf,
                      gotOut: held.gotOut,
                      openAt: openAt,
                      kitchen: kitchen,
                      wide: false,
                    ),
            ),
          ),
          _PhoneFoot(timeline: timeline, day: page.day, goTo: held.goTo),
        ],
      ),
    );
  }
}

class _ServingPill extends StatelessWidget {
  const _ServingPill({required this.serveAt});

  final int serveAt;

  static const _fill = Color(0xFFFBF1DA);
  static const _ink = Color(0xFF6E4A00);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: _fill,
      borderRadius: BorderRadius.circular(AnsiRadii.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(FLucideIcons.utensils, size: 11, color: _ink),
        const SizedBox(width: 4),
        Text(
          formatClock(serveAt),
          style: ansiMono(size: 10.5, weight: FontWeight.w500, color: _ink),
        ),
      ],
    ),
  );
}

/// The phone's foot: the next thing out, wherever the list has been scrolled
/// to, or when the first pan goes on. A tap goes to its step; the clock at
/// the right opens the Timers.
class _PhoneFoot extends HookConsumerWidget {
  const _PhoneFoot({
    required this.timeline,
    required this.day,
    required this.goTo,
  });

  final FeastTimeline timeline;
  final FeastDay day;
  final void Function(String stepId) goTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = useFeastClock(ref, day.day, every: const Duration(seconds: 1));
    if (timeline.timers.isEmpty) return const SizedBox.shrink();
    final running = feastRunning(day, at);
    final muted = ansiSans(size: 13.5, color: AnsiColors.muted);
    final strong = ansiSans(size: 14.5, weight: FontWeight.w600);

    void openTimers() => unawaited(
      showFeastTimersSheet(context, timeline: timeline, day: day, onStep: goTo),
    );

    // With nothing in, the next thing to go in.
    final coming = at == null || day.live.starts.isEmpty
        ? null
        : feastSteps(day.plan)
              .where(
                (s) =>
                    s.starts &&
                    !feastStartsItself(s, day.at(at)) &&
                    switch (feastStepState(s, day.at(at))) {
                      FeastStepState.coming || FeastStepState.due => true,
                      _ => false,
                    },
              )
              .firstOrNull;

    final (Widget line, VoidCallback onTap) = switch (running.firstOrNull) {
      final t? => (
        Row(
          children: [
            _marker(t),
            const SizedBox(width: 9),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: strong,
                  children: [
                    TextSpan(text: feastEndShort(t, day.plan)),
                    TextSpan(text: ' · at ${formatClock(t.end)}', style: muted),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 9),
            Text(
              feastLeftSaid(day.live.endOf(t, day.day).difference(at!)),
              key: const ValueKey('feast-timeline-foot-left'),
              style: ansiMono(size: 16, weight: FontWeight.w500),
            ),
          ],
        ),
        () => goTo(feastEndOf(t, day.plan).id),
      ),
      null when coming != null => (
        Row(
          children: [
            _marker(coming.task),
            const SizedBox(width: 9),
            Expanded(child: Text(coming.said, style: strong)),
            const SizedBox(width: 9),
            Text(formatClock(coming.at), style: ansiMono(size: 14)),
          ],
        ),
        () => goTo(coming.id),
      ),
      null => (
        Text(feastNothingInLine(timeline, day, at), style: muted),
        openTimers,
      ),
    };

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        bottom: MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: FTappable(
              key: const ValueKey('feast-timeline-foot'),
              behavior: HitTestBehavior.opaque,
              onPress: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: line,
              ),
            ),
          ),
          FTappable(
            key: const ValueKey('feast-foot-timers'),
            behavior: HitTestBehavior.opaque,
            semanticsLabel: 'Timers',
            onPress: openTimers,
            child: Container(
              constraints: const BoxConstraints(minWidth: 52, minHeight: 48),
              alignment: Alignment.center,
              child: running.length > 1
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AnsiColors.herbSoft,
                        borderRadius: BorderRadius.circular(AnsiRadii.pill),
                      ),
                      child: Text(
                        '+${running.length - 1}',
                        style: ansiMono(size: 12.5, color: AnsiColors.herbDeep),
                      ),
                    )
                  : const Icon(
                      FLucideIcons.timer,
                      size: 18,
                      color: AnsiColors.herbDeep,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _marker(FeastTask t) => t.station == null
      ? Icon(
          FLucideIcons.hourglass,
          size: 13,
          color: feastHueOf(timeline.lookOf(t.dish)).onTint,
        )
      : FeastDishDot(look: timeline.lookOf(t.dish));
}
