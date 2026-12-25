/// *Edit plan*: the steps as cards to drag, change, add and take out.
///
/// The cook picks the order and the times are worked out on this device
/// (`domain/feast_edit.dart`). A change that fits is kept at once, with one
/// line saying what it did and *Undo*; one that clashes waits, amber where it
/// was put, for the cook to move it to the nearest time that works, put it
/// back, or keep it anyway. What is cooking is locked, and what is done is
/// not here.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/text/curl_quotes.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/dashed_border_box.dart';
import '../../../shared/reorder_grip.dart';
import '../../../shared/write.dart';
import '../../planning/presentation/week_view_models.dart';
import '../data/feast_providers.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_edit.dart';
import '../domain/feast_ingredients.dart';
import '../domain/feast_live.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_steps.dart';
import '../domain/feast_timeline.dart';
import '../domain/home_kitchen.dart';
import 'feast_hands.dart';
import 'feast_step_sheet.dart';
import 'feast_steps_list.dart';
import 'feast_timers_list.dart';

const _uuid = Uuid();

/// How long a step added by hand is, and how far before dinner, until the
/// cook says otherwise.
const _addedMinutes = 5;
const _addedBefore = 60;

class FeastEditView extends HookConsumerWidget {
  const FeastEditView({
    required this.feastId,
    required this.day,
    required this.ingredients,
    this.kitchen,
    this.wide = false,
    super.key,
  });

  final String feastId;
  final FeastDay day;
  final FeastIngredients ingredients;
  final HomeKitchen? kitchen;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = useFeastMinute(
      ref,
      day.day,
      every: const Duration(seconds: 30),
    );
    // A change that clashes, shown where it was put and not kept yet.
    final pending = useState<FeastEditDraft?>(null);
    final said = useState<FeastSaid?>(null);

    final editor = FeastEditor(
      setup: day.setup,
      plan: day.plan,
      live: day.live,
      now: now,
    );
    final draft = pending.value;
    final shown = draft == null ? day.plan : _with(day.plan, draft.changes);
    final timeline = FeastTimeline.of(
      draft == null ? day.setup : day.setup.servingAt(draft.serveAt),
      shown,
    );
    final planned = {for (final s in feastSteps(day.saved)) s.id: s.at};
    final steps = _open(feastSteps(shown), now);

    Future<void> keep(FeastEditDraft d, String words) async {
      pending.value = null;
      final repo = ref.read(feastRepositoryProvider);
      final id = await ref.write(
        context,
        'change the plan',
        () => repo.edit(
          feastId,
          changes: editor.stored(d),
          serveAt: editor.storedServeAt(d),
          at: ref.read(clockProvider)(),
        ),
      );
      if (id == null || !context.mounted) return;
      final moved = d.serveAt != day.setup.serveAt;
      said.value = FeastSaid(
        words: '$words Dinner${moved ? '’s now' : ' still'} at',
        time: d.serveAt,
        undo: (context, ref) =>
            unawaited(ref.write(context, 'undo that', () => repo.undoEdit(id))),
      );
    }

    // What a change did, in words, before what it did to dinner.
    String did(FeastEditDraft d) {
      final task = d.changes[d.taskId]!;
      final at = formatClock(task.start);
      if (d.waitsFor case final need?) {
        return 'It needs ‘${need.label}’ first, so it’s at $at.';
      }
      return '${timeline.dishTitle(task.dish)} now at $at.';
    }

    void settle(FeastEditDraft d) {
      if (d.clashes.isEmpty) {
        unawaited(keep(d, did(d)));
      } else {
        pending.value = d;
        said.value = null;
      }
    }

    void drop(int from, int to) {
      if (from == to) return;
      final moved = steps[from];
      // Its own way out goes with it, so it is no neighbour.
      final others = [...steps]..removeAt(from);
      bool own(FeastStep s) => s.task.id == moved.task.id;
      final above = others.take(to).where((s) => !own(s)).lastOrNull;
      final below = others.skip(to).where((s) => !own(s)).firstOrNull;
      final task = day.plan.taskById(moved.task.id);
      if (task == null) return;
      final d = editor.drop(task, above: above, below: below);
      if (d.start == task.start && d.changes.length == 1) return;
      settle(d);
    }

    Future<void> remove(FeastTask task) async {
      final uncovered = editor.uncoveredWithout(task);
      if (uncovered.isNotEmpty) {
        final work = feastWorkSaid(uncovered, timeline, {
          for (final line in ingredients.forTask(task.id))
            line.lineId: line.name,
        });
        final sure = await askAnsi(
          context,
          title: 'Remove this step?',
          body: 'Nothing else in the plan covers $work.',
          confirm: 'Remove it',
          destructive: true,
        );
        if (!sure || !context.mounted) return;
      }
      await keep(editor.remove(task), 'Step removed.');
    }

    Future<void> open(FeastTask task, {bool added = false}) async {
      final edit = await showFeastStepSheet(
        context,
        timeline: timeline,
        plan: day.plan,
        task: task,
        kitchen: kitchen,
        added: added,
      );
      if (!context.mounted) return;
      switch (edit) {
        case null:
          return;
        case FeastStepRemoved():
          await remove(task);
        case FeastStepSaved(task: final changed):
          settle(editor.change(changed));
      }
    }

    void add() {
      final serveAt = day.setup.serveAt;
      unawaited(
        open(
          FeastTask(
            id: 'own-${_uuid.v4()}',
            dish: day.setup.dishes.first.id,
            label: '',
            kind: FeastTaskKind.hands,
            start: now ?? (serveAt - _addedBefore).clamp(0, serveAt),
            minutes: _addedMinutes,
          ),
          added: true,
        ),
      );
    }

    final side = wide ? 2.0 : 16.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomScrollView(
            key: const ValueKey('feast-edit'),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 6, side, 0),
                sliver: SliverReorderableList(
                  itemCount: steps.length,
                  onReorderItem: drop,
                  proxyDecorator: liftedRow,
                  itemBuilder: (context, i) => Padding(
                    key: ValueKey('feast-edit-${steps[i].id}'),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _EditRow(
                      step: steps[i],
                      index: i,
                      timeline: timeline,
                      place: timeline.placeOf(steps[i].task, kitchen: kitchen),
                      locked: editor.isLocked(steps[i].task),
                      plannedAt: planned[steps[i].id],
                      draft: draft?.taskId == steps[i].task.id ? draft : null,
                      wide: wide,
                      onOpen: () {
                        final task = day.plan.taskById(steps[i].task.id);
                        if (task != null) unawaited(open(task));
                      },
                      onMove: (at) {
                        final task = draft!.changes[draft.taskId]!;
                        final d = editor.change(task.movedTo(at));
                        unawaited(keep(d, did(d)));
                      },
                      onPutBack: () => pending.value = null,
                      onKeep: () => unawaited(keep(draft!, did(draft))),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 4, side, 24),
                sliver: SliverToBoxAdapter(
                  child: FTappable(
                    key: const ValueKey('feast-edit-add'),
                    behavior: HitTestBehavior.opaque,
                    onPress: add,
                    child: DashedBorderBox(
                      color: AnsiColors.muted,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            FLucideIcons.plus,
                            size: 17,
                            color: AnsiColors.herbDeep,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Add a step',
                            style: ansiSans(
                              size: 15,
                              weight: FontWeight.w600,
                              color: AnsiColors.herbDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        FeastSaidLine(
          said: said,
          gap: EdgeInsets.fromLTRB(
            side,
            8,
            side,
            12 + (wide ? 0 : MediaQuery.paddingOf(context).bottom),
          ),
        ),
      ],
    );
  }

  /// What can still change, and what is cooking, for its place in the order.
  List<FeastStep> _open(List<FeastStep> steps, int? now) {
    final kitchen = FeastKitchenNow(
      plan: day.plan,
      live: day.live,
      serveAt: day.setup.serveAt,
      now: now ?? 0,
    );
    return [
      for (final s in steps)
        if (now == null || feastStepState(s, kitchen) != FeastStepState.done) s,
    ];
  }

  static FeastPlan _with(FeastPlan plan, Map<String, FeastTask?> changes) =>
      FeastPlan(
        tasks: [
          for (final t in plan.tasks)
            if (!changes.containsKey(t.id)) t else ?changes[t.id],
          for (final MapEntry(:key, :value) in changes.entries)
            if (plan.taskById(key) == null) ?value,
        ],
      );
}

/// The recipe work in [sources], as a cook would say it: *step 3 of Nut
/// Roast and the plain flour*. [lineNames] names its recipe lines, by id.
String feastWorkSaid(
  Set<String> sources,
  FeastTimeline timeline,
  Map<String, String> lineNames,
) {
  final said = <String>{};
  for (final s in sources) {
    if (s.startsWith('line:')) {
      if (lineNames[s.substring('line:'.length)] case final n?) {
        said.add('the ${n.toLowerCase()}');
      }
      continue;
    }
    final parts = s.substring(s.indexOf(':') + 1).split('.');
    if (parts.length < 2) continue;
    said.add('step ${parts[1]} of ${timeline.dishTitle(parts.first)}');
  }
  if (said.isEmpty) return 'this part of the recipe';
  final all = said.toList();
  if (all.length == 1) return all.single;
  return '${all.sublist(0, all.length - 1).join(', ')} and ${all.last}';
}

class _EditRow extends StatelessWidget {
  const _EditRow({
    required this.step,
    required this.index,
    required this.timeline,
    required this.place,
    required this.locked,
    required this.plannedAt,
    required this.wide,
    required this.onOpen,
    required this.onMove,
    required this.onPutBack,
    required this.onKeep,
    this.draft,
  });

  final FeastStep step;
  final int index;
  final FeastTimeline timeline;
  final String? place;
  final bool locked;
  final int? plannedAt;
  final bool wide;
  final VoidCallback onOpen;
  final void Function(int at) onMove;
  final VoidCallback onPutBack;
  final VoidCallback onKeep;

  /// The change to this step that clashes, waiting for the cook.
  final FeastEditDraft? draft;

  @override
  Widget build(BuildContext context) {
    final out = step.kind == FeastStepKind.takeOut;
    final clashing = draft != null && !out;
    final small = ansiSans(size: wide ? 14 : 13, color: AnsiColors.muted);
    final card = FeastStepCard(
      step: step,
      timeline: timeline,
      wide: wide,
      plannedAt: plannedAt,
      fill: clashing ? AnsiColors.caution : null,
      edge: clashing ? AnsiColors.aging : AnsiColors.line,
      about: [
        if (locked && place == null) 'under way',
        if (locked && place != null) 'cooking',
        if (!locked) ...[
          ?place,
          if (!out && step.task.minutes > 0) feastStepLength(step.task.minutes),
        ],
      ],
      trailing: locked
          ? const Icon(
              FLucideIcons.lock,
              size: 20,
              color: AnsiColors.muted,
              semanticLabel: 'Under way, so it stays',
            )
          : out
          ? null
          : DragGrip(index: index, large: true),
      children: [
        if (out && !locked)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('with ${formatClock(step.task.start)}', style: small),
          ),
      ],
    );
    final row = locked
        ? Opacity(opacity: 0.6, child: card)
        : FTappable(
            semanticsLabel: 'Change ${step.words}',
            onPress: onOpen,
            child: card,
          );
    if (!clashing) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: 6),
        _ClashCard(
          draft: draft!,
          onMove: onMove,
          onPutBack: onPutBack,
          onKeep: onKeep,
        ),
      ],
    );
  }
}

/// What a move clashes with, under the step that was moved, and what to do
/// about it.
class _ClashCard extends StatelessWidget {
  const _ClashCard({
    required this.draft,
    required this.onMove,
    required this.onPutBack,
    required this.onKeep,
  });

  final FeastEditDraft draft;
  final void Function(int at) onMove;
  final VoidCallback onPutBack;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('feast-edit-clash'),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
    decoration: BoxDecoration(
      color: AnsiColors.caution,
      border: Border.all(color: AnsiColors.cautionLine),
      borderRadius: BorderRadius.circular(AnsiRadii.card),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in draft.clashes)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    FLucideIcons.triangleAlert,
                    size: 16,
                    color: AnsiColors.cautionInk,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    curlQuotes(c),
                    style: ansiSans(
                      size: 14.5,
                      height: 1.35,
                      color: AnsiColors.cautionInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (draft.fits case final at?)
              FeastStepButton(
                key: const ValueKey('feast-edit-move'),
                label: 'Move to ${formatClock(at)}',
                filled: true,
                onPress: () => onMove(at),
              ),
            FeastStepButton(
              key: const ValueKey('feast-edit-back'),
              label: 'Put it back',
              onPress: onPutBack,
            ),
          ],
        ),
        FTappable(
          key: const ValueKey('feast-edit-keep'),
          behavior: HitTestBehavior.opaque,
          onPress: onKeep,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Text(
              'Keep it here anyway',
              style: ansiSans(size: 14, color: AnsiColors.cautionInk).copyWith(
                decoration: TextDecoration.underline,
                decorationColor: AnsiColors.cautionInk,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
