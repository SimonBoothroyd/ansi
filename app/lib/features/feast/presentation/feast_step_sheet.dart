/// One step of the plan, everything on it changeable: its words, when it
/// starts, how long it takes, where it is and what has to come first. A way
/// in and its way out are one sheet, and *Add a step* is the same sheet,
/// empty.
library;

import 'dart:async';

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_stepper_row.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_timeline.dart';
import '../domain/home_kitchen.dart';
import 'feast_steps_list.dart' show feastStepLength;

/// How far *Oven at* moves with a tap, and where it stops.
const _ovenStep = 5;
const _ovenLeast = 50;
const _ovenMost = 300;

/// What an oven is set to when nothing in it says.
const _ovenGuess = 200;

/// What the sheet was closed with: the step as it now is, or that it is to
/// go.
sealed class FeastStepEdit {
  const FeastStepEdit();
}

class FeastStepSaved extends FeastStepEdit {
  const FeastStepSaved(this.task);
  final FeastTask task;
}

class FeastStepRemoved extends FeastStepEdit {
  const FeastStepRemoved();
}

/// Opens the sheet on [task], or, when it is [added], on a step the plan does
/// not have yet. Null when it was closed with nothing changed.
Future<FeastStepEdit?> showFeastStepSheet(
  BuildContext context, {
  required FeastTimeline timeline,
  required FeastPlan plan,
  required FeastTask task,
  HomeKitchen? kitchen,
  bool added = false,
}) => showAnsiSheet<FeastStepEdit>(
  context: context,
  builder: (_) => _StepSheet(
    timeline: timeline,
    plan: plan,
    task: task,
    kitchen: kitchen,
    added: added,
  ),
);

/// The tasks [task] can be made to wait on: every other but those that wait
/// on it already, its own dish's first, each in time order.
List<FeastTask> feastCanNeed(FeastTask task, FeastPlan plan) {
  final waiting = <String>{task.id};
  var grew = true;
  while (grew) {
    grew = false;
    for (final t in plan.tasks) {
      if (t.after.any(waiting.contains) && waiting.add(t.id)) grew = true;
    }
  }
  return [
    for (final t in plan.tasks)
      if (!waiting.contains(t.id)) t,
  ]..sort((a, b) {
    final own = (a.dish == task.dish ? 0 : 1) - (b.dish == task.dish ? 0 : 1);
    return own != 0 ? own : a.start.compareTo(b.start);
  });
}

/// What [ovenId] is set to for [task]: its own figure when it is already
/// there, else what is in it at the time, else the last thing before.
int feastOvenTempFor(FeastTask task, String ovenId, FeastPlan plan) {
  if (task.station case OvenStation(
    ovenId: final own,
    :final tempC,
  ) when own == ovenId) {
    return tempC;
  }
  FeastTask? last;
  for (final t in plan.tasks) {
    if (t.id == task.id) continue;
    if (t.station case OvenStation(ovenId: final own) when own == ovenId) {
      if (t.start <= task.start && (last == null || t.start > last.start)) {
        last = t;
      }
    }
  }
  return switch (last?.station) {
    OvenStation(:final tempC) => tempC,
    _ => _ovenGuess,
  };
}

/// [task] put at [station], or in the hands when it is null: what goes in an
/// oven cooks by itself, and what comes off everything is a job again unless
/// it was a rest.
FeastTask feastTaskAt(FeastTask task, FeastStation? station, FeastTask was) =>
    task.copyWith(
      station: () => station,
      kind: switch (station) {
        OvenStation() => FeastTaskKind.passive,
        HobStation() =>
          was.station is HobStation ? was.kind : FeastTaskKind.passive,
        null => was.station == null ? was.kind : FeastTaskKind.hands,
      },
    );

class _StepSheet extends HookWidget {
  const _StepSheet({
    required this.timeline,
    required this.plan,
    required this.task,
    required this.added,
    this.kitchen,
  });

  final FeastTimeline timeline;
  final FeastPlan plan;
  final FeastTask task;
  final bool added;
  final HomeKitchen? kitchen;

  @override
  Widget build(BuildContext context) {
    final words = useTextEditingController(text: task.label);
    useListenable(words);
    final edited = useState(task);
    final open = useState<_Open?>(null);
    final t = edited.value;
    final value = ansiSans(size: 15, color: AnsiColors.muted);
    final alone = t.kind == FeastTaskKind.passive;
    final placed = t.station != null;
    final hob = t.station is HobStation;

    void toggle(_Open which) => open.value = open.value == which ? null : which;
    void save() => popIfCurrent<FeastStepEdit>(
      context,
      FeastStepSaved(t.copyWith(label: words.text.trim())),
    );

    return AnsiSheetShell(
      dismiss: AnsiSheetDismiss.none,
      topPadding: 18,
      scrollable: true,
      children: [
        if (added) ...[
          Text('Add a step', style: ansiSerif(size: AnsiType.heading)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final d in timeline.setup.dishes)
                AnsiChip(
                  key: ValueKey('feast-edit-dish-${d.id}'),
                  label: d.title,
                  selected: t.dish == d.id,
                  onTap: () => edited.value = FeastTask(
                    id: t.id,
                    dish: d.id,
                    label: t.label,
                    kind: t.kind,
                    start: t.start,
                    minutes: t.minutes,
                    station: t.station,
                    after: t.after,
                  ),
                ),
            ],
          ),
        ] else
          Text(
            timeline.dishTitle(t.dish).toUpperCase(),
            style: ansiMono(
              size: 11,
              color: AnsiColors.herb,
              letterSpacing: 1.6,
            ),
          ),
        const SizedBox(height: 10),
        FTextField(
          key: const ValueKey('feast-edit-words'),
          hint: 'What to do',
          minLines: 1,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          control: FTextFieldControl.managed(controller: words),
        ),
        const SizedBox(height: 4),
        _Line(
          label: !alone || !placed
              ? 'Starts'
              : hob
              ? 'On at'
              : 'In at',
          child: _HoldStepper(
            name: 'start',
            value: formatClock(t.start),
            onMinus: t.start <= 0
                ? null
                : () => edited.value = edited.value.movedTo(
                    edited.value.start - 1,
                  ),
            onPlus: t.start >= kMinutesInDay - 1
                ? null
                : () => edited.value = edited.value.movedTo(
                    edited.value.start + 1,
                  ),
          ),
        ),
        _Line(
          label: alone && placed ? 'Cooks for' : 'Takes',
          child: _HoldStepper(
            name: 'minutes',
            value: feastStepLength(t.minutes),
            onMinus: t.minutes <= 1
                ? null
                : () => edited.value = edited.value.copyWith(
                    minutes: edited.value.minutes - 1,
                  ),
            onPlus: () => edited.value = edited.value.copyWith(
              minutes: edited.value.minutes + 1,
            ),
          ),
        ),
        _Line(
          label: !alone || !placed
              ? 'Done at'
              : hob
              ? 'Off at'
              : 'Out at',
          child: Text(
            formatClock(t.end),
            key: const ValueKey('feast-edit-end'),
            style: ansiMono(size: 15, color: AnsiColors.muted),
          ),
        ),
        _Line(
          key: const ValueKey('feast-edit-where'),
          label: 'Where',
          onTap: () => toggle(_Open.where),
          child: Text(
            timeline.placeOf(t, kitchen: kitchen) ??
                (alone ? 'Waits by itself' : 'By hand'),
            textAlign: TextAlign.end,
            style: value,
          ),
        ),
        if (open.value == _Open.where)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (label, station) in _places(t))
                  AnsiChip(
                    key: ValueKey('feast-edit-at-$label'),
                    label: label,
                    selected:
                        label ==
                        (timeline.placeOf(t, kitchen: kitchen) ??
                            _noPlace(task)),
                    onTap: () => edited.value = feastTaskAt(t, station, task),
                  ),
              ],
            ),
          ),
        if (t.station case final OvenStation oven)
          _Line(
            label: 'Oven at',
            child: _HoldStepper(
              name: 'temp',
              value: '${oven.tempC}°C',
              onMinus: oven.tempC <= _ovenLeast
                  ? null
                  : () => edited.value = _warmer(edited.value, -_ovenStep),
              onPlus: oven.tempC >= _ovenMost
                  ? null
                  : () => edited.value = _warmer(edited.value, _ovenStep),
            ),
          ),
        _Line(
          key: const ValueKey('feast-edit-needs'),
          label: 'Needs first',
          onTap: () => toggle(_Open.needs),
          child: Text(
            [
                  for (final id in t.after) ?plan.taskById(id)?.label,
                ].join(', ').isEmpty
                ? 'Nothing'
                : [
                    for (final id in t.after) ?plan.taskById(id)?.label,
                  ].join(', '),
            textAlign: TextAlign.end,
            style: value,
          ),
        ),
        if (open.value == _Open.needs)
          for (final other in feastCanNeed(task, plan))
            _NeedRow(
              key: ValueKey('feast-edit-need-${other.id}'),
              task: other,
              dish: timeline.dishTitle(other.dish),
              on: t.after.contains(other.id),
              onTap: () => edited.value = t.copyWith(
                after: t.after.contains(other.id)
                    ? [
                        for (final id in t.after)
                          if (id != other.id) id,
                      ]
                    : [...t.after, other.id],
              ),
            ),
        if (!added)
          FTappable(
            key: const ValueKey('feast-edit-remove'),
            behavior: HitTestBehavior.opaque,
            onPress: () =>
                popIfCurrent<FeastStepEdit>(context, const FeastStepRemoved()),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Text(
                'Remove this step',
                style: ansiSans(size: 15, color: AnsiColors.gone),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            FButton(
              key: const ValueKey('feast-edit-cancel'),
              mainAxisSize: MainAxisSize.min,
              variant: FButtonVariant.ghost,
              onPress: () => popIfCurrent<FeastStepEdit>(context),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FButton(
                key: const ValueKey('feast-edit-save'),
                onPress: words.text.trim().isEmpty ? null : save,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _noPlace(FeastTask was) =>
      was.station == null && was.kind == FeastTaskKind.passive
      ? 'Waits by itself'
      : 'By hand';

  static FeastTask _warmer(FeastTask t, int by) => switch (t.station) {
    final OvenStation o => t.copyWith(
      station: () => OvenStation(
        ovenId: o.ovenId,
        shelf: o.shelf,
        tempC: (o.tempC + by).clamp(_ovenLeast, _ovenMost),
      ),
    ),
    _ => t,
  };

  /// Everywhere the step can be, each once in the kitchen's words. Two places
  /// on one shelf share their words: the one it has, else one that is free.
  List<(String, FeastStation?)> _places(FeastTask t) {
    final out = <String, FeastStation?>{_noPlace(task): null};
    final kitchenNow = timeline.setup.kitchen;
    for (final oven in kitchenNow.ovens) {
      final tempC = feastOvenTempFor(t, oven.id, plan);
      for (var place = 1; place <= oven.shelves; place++) {
        final station = OvenStation(
          ovenId: oven.id,
          shelf: place,
          tempC: tempC,
        );
        final words = timeline.placeOf(
          t.copyWith(station: () => station),
          kitchen: kitchen,
        )!;
        if (!out.containsKey(words) ||
            station == t.station ||
            (out[words] != t.station &&
                _taken(t, out[words]!) &&
                !_taken(t, station))) {
          out[words] = station;
        }
      }
    }
    for (var ring = 1; ring <= kitchenNow.hobRings; ring++) {
      out['Hob · ring $ring'] = HobStation(ring: ring);
    }
    return [for (final MapEntry(:key, :value) in out.entries) (key, value)];
  }

  bool _taken(FeastTask t, FeastStation at) => plan.tasks.any(
    (o) =>
        o.id != t.id &&
        o.overlaps(t) &&
        switch ((o.station, at)) {
          (final OvenStation a, final OvenStation b) =>
            a.ovenId == b.ovenId && a.shelf == b.shelf,
          _ => false,
        },
  );
}

enum _Open { where, needs }

/// One line of the sheet: what it is, and its value or its stepper.
class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.child,
    this.onTap,
    super.key,
  });

  final String label;
  final Widget child;

  /// Opens what it can be; null for a line that is its own control.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final line = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        children: [
          Text(label, style: ansiSans(size: 15)),
          const SizedBox(width: 14),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: child),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            const Icon(
              FLucideIcons.chevronRight,
              size: 16,
              color: AnsiColors.muted,
            ),
          ],
        ],
      ),
    );
    final tap = onTap;
    return tap == null
        ? line
        : FTappable(
            behavior: HitTestBehavior.opaque,
            onPress: tap,
            child: line,
          );
  }
}

/// `−  13:13  +`: a tap moves it by one, and holding keeps it going.
class _HoldStepper extends HookWidget {
  const _HoldStepper({
    required this.name,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String name;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    final held = useRef<Timer?>(null);
    final minus = useRef(onMinus)..value = onMinus;
    final plus = useRef(onPlus)..value = onPlus;
    void stop() {
      held.value?.cancel();
      held.value = null;
    }

    useEffect(() => stop, const []);
    return GestureDetector(
      onLongPressStart: (at) {
        final box = context.findRenderObject()! as RenderBox;
        final step = at.localPosition.dx < box.size.width / 2 ? minus : plus;
        held.value = Timer.periodic(const Duration(milliseconds: 80), (_) {
          if (step.value case final go?) {
            go();
          } else {
            stop();
          }
        });
      },
      onLongPressEnd: (_) => stop(),
      onLongPressCancel: stop,
      child: KeyedSubtree(
        key: ValueKey('feast-edit-$name'),
        child: AnsiStepperRow(
          small: true,
          onDecrement: onMinus,
          onIncrement: onPlus,
          value: Container(
            constraints: const BoxConstraints(minWidth: 84),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            child: Text(
              value,
              style: ansiMono(size: 16, weight: FontWeight.w500),
            ),
          ),
        ),
      ),
    );
  }
}

/// One step this one can wait on.
class _NeedRow extends StatelessWidget {
  const _NeedRow({
    required this.task,
    required this.dish,
    required this.on,
    required this.onTap,
    super.key,
  });

  final FeastTask task;
  final String dish;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FTappable(
    behavior: HitTestBehavior.opaque,
    semanticsLabel: on ? '${task.label}, needed first' : task.label,
    onPress: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: on ? AnsiColors.herb : AnsiColors.surface,
              border: Border.all(
                color: on ? AnsiColors.herb : AnsiColors.muted,
                width: 1.5,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: on
                ? const Icon(
                    FLucideIcons.check,
                    size: 14,
                    color: AnsiColors.surface,
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.label, style: ansiSans(size: 14.5)),
                Text(
                  '$dish · ${formatClock(task.start)}',
                  style: ansiSans(size: 12.5, color: AnsiColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
