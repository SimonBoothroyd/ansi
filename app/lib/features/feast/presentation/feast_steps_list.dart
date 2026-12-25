/// *Steps*: the plan as a list you cook from, and what its page opens on.
///
/// Every step in time order, whichever dish it is for, one full-width row
/// each: when, which dish, where and for how long, the instruction in full
/// (no line limit, never an ellipsis), and under it what it needs, amounts
/// first. Anything that cooks is two rows, putting it in and taking it out
/// (`domain/feast_steps.dart`), so its timer waits where the cook will want
/// it. Between the rows: the oven coming on or changing, a stretch with
/// nothing to do, and the table.
///
/// On the feast's day a job for hands is ticked with a tap; what cooks has a
/// button, *It's in* and *It's out*, filled in when it is due and there
/// before its time too. A second tap on a done row undoes it. A done row
/// stays where it is, so nothing moves under a finger.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_ingredients.dart';
import '../domain/feast_live.dart';
import '../domain/feast_now.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_steps.dart';
import '../domain/feast_timeline.dart';
import '../domain/home_kitchen.dart';
import 'feast_dish_palette.dart';
import 'feast_hands.dart';
import 'feast_timers_list.dart';

/// The shortest stretch with nothing to do that the list says.
const kFeastStepsShortestGap = 5;

class FeastStepsList extends StatelessWidget {
  const FeastStepsList({
    required this.timeline,
    required this.day,
    required this.ingredients,
    this.now,
    this.hands,
    this.clashes = const {},
    this.onRecipe,
    this.kitchen,
    this.keyOf,
    this.openAt,
    this.wide = false,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastDay day;
  final FeastIngredients ingredients;

  /// The kitchen now, and what a tap does; null on any day but the feast's.
  final FeastKitchenNow? now;
  final FeastHands? hands;

  /// The tasks a clash names, edged in amber.
  final Set<String> clashes;

  /// Opens a job's recipe, at the step it comes from; null for a job whose
  /// recipe is not here.
  final VoidCallback? Function(FeastTask task)? onRecipe;

  /// The home's kitchen, for an oven place's shelf.
  final HomeKitchen? kitchen;

  /// The key a step's row wears, for the page to scroll to it.
  final Key? Function(String stepId)? keyOf;

  /// Put on the first step not done, for the page to open at.
  final Key? openAt;

  /// Read from a counter rather than a hand: larger words.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final steps = feastSteps(day.plan);
    final planned = {for (final s in feastSteps(day.saved)) s.id: s.at};
    final next = steps.where((s) => _open(s, now)).firstOrNull;
    final notes = _notes(steps)..sort((a, b) => a.at.compareTo(b.at));

    final children = <Widget>[];
    var n = 0;
    for (final s in steps) {
      while (n < notes.length && notes[n].at <= s.at) {
        children.add(notes[n++].note);
      }
      final row = KeyedSubtree(
        key: keyOf?.call(s.id),
        child: FeastStepRow(
          key: ValueKey('feast-step-${s.id}'),
          step: s,
          timeline: timeline,
          day: day,
          now: now,
          hands: hands,
          clash: clashes.contains(s.task.id),
          plannedAt: planned[s.id],
          place: timeline.placeOf(s.task, kitchen: kitchen),
          needs: s.kind == FeastStepKind.takeOut
              ? const []
              : ingredients.forTask(s.task.id),
          onRecipe: onRecipe?.call(s.task),
          wide: wide,
        ),
      );
      children.add(
        identical(s, next) ? KeyedSubtree(key: openAt, child: row) : row,
      );
    }
    while (n < notes.length) {
      children.add(notes[n++].note);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          c,
        ],
      ],
    );
  }

  /// Whether [s] is still ahead of the kitchen or under way: not done, nor a
  /// rest that starts itself.
  static bool _open(FeastStep s, FeastKitchenNow? now) =>
      now == null ||
      (feastStepState(s, now) != FeastStepState.done &&
          !feastStartsItself(s, now));

  /// What is said between the rows, and when.
  List<({int at, Widget note})> _notes(List<FeastStep> steps) => [
    for (final use in timeline.ovens)
      for (final span in use.spans)
        (
          at: span.start,
          note: _Note(
            key: ValueKey('feast-steps-oven-${use.oven.id}-${span.start}'),
            icon: FLucideIcons.flame,
            text: feastOvenChange(use, span),
            at: span.start,
            fill: AnsiColors.caution,
            ink: AnsiColors.cautionInk,
          ),
        ),
    for (final free in feastFreeStretches(steps, least: kFeastStepsShortestGap))
      (
        at: free.start,
        note: _Note(
          key: ValueKey('feast-steps-free-${free.start}'),
          icon: FLucideIcons.coffee,
          text: '${free.minutes} min free',
          at: free.start,
          fill: AnsiColors.herbSoft,
          ink: AnsiColors.herbDeep,
        ),
      ),
    (
      at: timeline.serveAt,
      note: _Note(
        key: const ValueKey('feast-steps-serve'),
        icon: FLucideIcons.utensils,
        text: 'On the table',
        at: timeline.serveAt,
        fill: AnsiColors.herbDeep,
        ink: AnsiColors.surface,
      ),
    ),
  ];
}

/// An oven coming on or changing: `Oven on, 200°C`, `Oven 2 up to 220°C`.
String feastOvenChange(FeastOvenUse use, FeastOvenSpan span) =>
    switch (span.fromC) {
      null => '${use.title} on, ${span.tempC}°C',
      final from when from < span.tempC => '${use.title} up to ${span.tempC}°C',
      _ => '${use.title} down to ${span.tempC}°C',
    };

/// How long a job lasts: `18 min`, `1 h`, `1 h 20 min`.
String feastStepLength(int minutes) {
  if (minutes < 60) return '$minutes min';
  final m = minutes % 60;
  return m == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h $m min';
}

/// The card every step sits on, in the list and while editing: the dish's
/// colour down its edge, when it is, whose it is, and its words. What stands
/// at its right and under its words is the caller's.
class FeastStepCard extends StatelessWidget {
  const FeastStepCard({
    required this.step,
    required this.timeline,
    required this.wide,
    this.plannedAt,
    this.about = const [],
    this.alert,
    this.fill,
    this.edge = AnsiColors.line,
    this.thick = false,
    this.done = false,
    this.onRecipe,
    this.trailing,
    this.children = const [],
    super.key,
  });

  final FeastStep step;
  final FeastTimeline timeline;
  final bool wide;

  /// When the plan had it, when that is not when it is now: struck out.
  final int? plannedAt;

  /// Where it is, how long it takes.
  final List<String> about;

  /// Said after those, in amber: *late*, *time's up*.
  final String? alert;

  /// Null reads it from the step: tinted for what cooks or waits by itself.
  final Color? fill;
  final Color edge;
  final bool thick;
  final bool done;
  final VoidCallback? onRecipe;
  final Widget? trailing;

  /// Under the words.
  final List<Widget> children;

  /// Whether it is nobody's hands that do it.
  static bool _alone(FeastStep s) =>
      s.kind == FeastStepKind.takeOut || s.kind == FeastStepKind.wait;

  @override
  Widget build(BuildContext context) {
    final task = step.task;
    final look = timeline.lookOf(task.dish);
    final hue = feastHueOf(look);
    final alone = _alone(step);
    final small = ansiSans(size: wide ? 13.5 : 12.5, color: AnsiColors.muted);
    TextStyle struck(TextStyle style) => done
        ? style.copyWith(
            decoration: TextDecoration.lineThrough,
            decorationColor: style.color,
          )
        : style;

    final line = Text.rich(
      TextSpan(
        style: small,
        children: [
          TextSpan(
            text: timeline.dishTitle(task.dish),
            style: small.copyWith(
              color: hue.onTint,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onRecipe != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(
                FLucideIcons.chevronRight,
                size: wide ? 15 : 14,
                color: hue.onTint,
              ),
            ),
          if (about.isNotEmpty) TextSpan(text: ' · ${about.join(' · ')}'),
          if (alert case final alert?)
            TextSpan(
              text: ' · $alert',
              style: small.copyWith(
                color: AnsiColors.cautionInk,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
    // The row's own room above the line and beside it is the link's too: the
    // line alone is too thin for a finger.
    final top = wide ? 13.0 : 11.0;
    final padded = Padding(
      padding: EdgeInsets.only(top: top, bottom: 3, right: 12),
      child: line,
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onRecipe case final open?)
          FTappable(
            key: ValueKey('feast-recipe-${step.id}'),
            behavior: HitTestBehavior.opaque,
            semanticsLabel: 'Recipe, ${timeline.dishTitle(task.dish)}',
            onPress: open,
            child: padded,
          )
        else
          padded,
        Text(
          step.words,
          style: struck(
            ansiSans(
              size: wide ? 19 : 16.5,
              weight: alone ? FontWeight.w500 : FontWeight.w600,
              height: 1.28,
            ),
          ),
        ),
        if (step.under case final under?)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(under, style: small),
          ),
      ],
    );

    final clock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatClock(step.at),
          maxLines: 1,
          softWrap: false,
          style: ansiMono(size: wide ? 17 : 14, weight: FontWeight.w500),
        ),
        if (plannedAt case final was? when was != step.at)
          Text(
            formatClock(was),
            key: ValueKey('feast-was-${step.id}'),
            semanticsLabel: 'was ${formatClock(was)}',
            maxLines: 1,
            softWrap: false,
            style: ansiMono(size: wide ? 13 : 11.5, color: AnsiColors.muted)
                .copyWith(
                  decoration: TextDecoration.lineThrough,
                  decorationColor: AnsiColors.muted,
                ),
          ),
      ],
    );

    final row = Container(
      decoration: BoxDecoration(
        color: fill ?? (alone ? hue.tint : AnsiColors.surface),
        border: Border.all(
          color: edge,
          width: thick ? 2 : 1,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
        borderRadius: BorderRadius.circular(AnsiRadii.card),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AnsiRadii.card),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 8,
              child: CustomPaint(painter: _BarPainter(look: look)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                wide ? 22 : 18,
                0,
                12,
                wide ? 14 : 12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: wide ? 66 : 50,
                    padding: EdgeInsets.only(top: top),
                    child: clock,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [words, ...children],
                    ),
                  ),
                  if (trailing case final trailing?) ...[
                    const SizedBox(width: 10),
                    Padding(
                      padding: EdgeInsets.only(top: top),
                      child: trailing,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Opacity(opacity: done ? 0.45 : 1, child: row);
  }
}

/// One step, with what it needs, its timer and its button.
class FeastStepRow extends StatelessWidget {
  const FeastStepRow({
    required this.step,
    required this.timeline,
    required this.day,
    required this.place,
    required this.needs,
    required this.wide,
    this.now,
    this.hands,
    this.clash = false,
    this.plannedAt,
    this.onRecipe,
    super.key,
  });

  final FeastStep step;
  final FeastTimeline timeline;
  final FeastDay day;
  final FeastKitchenNow? now;
  final FeastHands? hands;
  final bool clash;
  final int? plannedAt;
  final String? place;
  final List<FeastJobLine> needs;
  final bool wide;
  final VoidCallback? onRecipe;

  @override
  Widget build(BuildContext context) {
    final task = step.task;
    final kitchen = now;
    final hands = this.hands;
    final state = kitchen == null ? null : feastStepState(step, kitchen);
    final done = state == FeastStepState.done;
    final up = state == FeastStepState.timeUp;
    // What heats for it has run its time: it is wanted now, whatever the
    // plan says.
    final heated = switch (step.before) {
      final b? when kitchen != null && !done =>
        kitchen.live.isStarted(b.id) &&
            !kitchen.live.isTicked(b.id) &&
            b.end <= kitchen.now,
      _ => false,
    };
    final due = state == FeastStepState.due || heated;
    final late =
        step.kind == FeastStepKind.hands &&
        state == FeastStepState.due &&
        task.end <= kitchen!.now;

    final action = kitchen == null || hands == null || done
        ? null
        : _action(kitchen, hands, state!, filled: due || up);
    final running = switch (step) {
      _ when kitchen == null || done => null,
      _ when state == FeastStepState.running => task,
      FeastStep(before: final b?)
          when kitchen.live.isStarted(b.id) &&
              !kitchen.live.isTicked(b.id) &&
              b.end > kitchen.now =>
        b,
      _ => null,
    };
    final hue = feastHueOf(timeline.lookOf(task.dish));
    final undo = done && hands != null ? feastUndoOf(step, kitchen!) : null;
    final ticks = step.kind == FeastStepKind.hands && hands != null;
    // On a wide row a lone button or word sits at the right, on the line of
    // the words; under them, beside a running timer's figure.
    final beside = wide && running == null && !up;

    final card = FeastStepCard(
      step: step,
      timeline: timeline,
      wide: wide,
      plannedAt: done ? null : plannedAt,
      onRecipe: onRecipe,
      about: [
        if (!up) ?place,
        if (!done && step.kind != FeastStepKind.takeOut && task.minutes > 0)
          feastStepLength(task.minutes),
      ],
      alert: up
          ? 'time’s up'
          : late
          ? 'late'
          : null,
      fill: up ? AnsiColors.caution : null,
      edge: late || clash
          ? AnsiColors.aging
          : up
          ? AnsiColors.cautionLine
          : due
          ? AnsiColors.herb
          : AnsiColors.line,
      thick: late || clash || (due && !up),
      done: done,
      trailing: kitchen == null
          ? null
          : done || ticks
          ? FeastTickMark(ticked: done, size: wide ? 30 : 26)
          : beside
          ? action
          : null,
      children: [
        if (needs.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final line in needs)
                _Need(
                  key: ValueKey('feast-need-${task.id}-${line.lineId}'),
                  line: line,
                  // Said when the job is not only for its own dish.
                  forDish: needs.any((n) => n.dish != task.dish)
                      ? timeline.dishTitle(line.dish)
                      : null,
                  wide: wide,
                ),
            ],
          ),
        ],
        if (running case final t?) ...[
          const SizedBox(height: 10),
          _Countdown(day: day, task: t, hue: hue, wide: wide, action: action),
        ] else if (!beside && action != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: step.kind == FeastStepKind.wait || action is Text
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: action,
          ),
        ],
      ],
    );

    final onTap = switch (state) {
      FeastStepState.done when undo != null => () => hands!.undo(step),
      FeastStepState.coming ||
      FeastStepState.due when ticks => () => hands.act(step),
      _ => null,
    };
    if (onTap == null) return card;
    return FTappable(
      semanticsLabel: done ? '${step.words}, done' : step.words,
      onPress: onTap,
      child: done
          ? KeyedSubtree(key: ValueKey('feast-ticked-${step.id}'), child: card)
          : card,
    );
  }

  /// The buttons, or the words where there is nothing to press yet.
  Widget? _action(
    FeastKitchenNow kitchen,
    FeastHands hands,
    FeastStepState state, {
    required bool filled,
  }) {
    final small = ansiSans(size: wide ? 14.5 : 13.5, color: AnsiColors.muted);
    if (step.kind == FeastStepKind.hands) return null;
    if (step.kind == FeastStepKind.takeOut && state == FeastStepState.coming) {
      return Text(
        '${feastStepLength(step.task.minutes)}, once it’s '
        '${step.task.station is HobStation ? 'on' : 'in'}',
        style: small,
      );
    }
    if (feastStartsItself(step, kitchen)) {
      return Text(_startsWhen(kitchen), style: small);
    }
    // The oven warms by itself once it is on: nothing to say at its end.
    if (step.kind == FeastStepKind.warmUp && state == FeastStepState.running) {
      return null;
    }
    final up = state == FeastStepState.timeUp;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        if (up)
          FeastStepButton(
            key: ValueKey('feast-more-${step.id}'),
            label: '+$kFeastMoreMinutes min',
            onPress: () => hands.more(step),
          ),
        FeastStepButton(
          key: ValueKey('feast-do-${step.id}'),
          label: feastDoesNow(step, state),
          filled: filled,
          onPress: () => hands.act(step),
        ),
      ],
    );
  }

  /// What a rest is waiting for: *starts when it's out*.
  String _startsWhen(FeastKitchenNow kitchen) {
    for (final id in step.task.after) {
      final before = kitchen.plan.taskById(id);
      if (before == null || kitchen.isDone(before)) continue;
      if (before.kind == FeastTaskKind.passive) {
        if (before.station is OvenStation) return 'starts when it’s out';
        if (before.station is HobStation) return 'starts when it’s off';
      }
    }
    return 'starts when the step before is done';
  }
}

/// A step's button: filled when it is wanted now, outlined before that.
class FeastStepButton extends StatelessWidget {
  const FeastStepButton({
    required this.label,
    required this.onPress,
    this.filled = false,
    super.key,
  });

  final String label;
  final VoidCallback onPress;
  final bool filled;

  @override
  Widget build(BuildContext context) => FButton(
    mainAxisSize: MainAxisSize.min,
    variant: filled ? FButtonVariant.primary : FButtonVariant.outline,
    onPress: onPress,
    child: Text(label),
  );
}

/// A running timer on its step: how far through, how long is left, and the
/// button that ends it.
class _Countdown extends HookConsumerWidget {
  const _Countdown({
    required this.day,
    required this.task,
    required this.hue,
    required this.wide,
    this.action,
  });

  final FeastDay day;
  final FeastTask task;
  final FeastHue hue;
  final bool wide;
  final Widget? action;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = useFeastClock(ref, day.day, every: const Duration(seconds: 1));
    if (at == null) return const SizedBox.shrink();
    final left = day.live.endOf(task, day.day).difference(at);
    final whole = Duration(minutes: task.minutes).inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeastTimerBar(
          share: whole == 0 ? 1 : 1 - left.inSeconds / whole,
          fill: hue.solid,
          track: AnsiColors.ink.withValues(alpha: 0.12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: formatTimeLeft(left),
                    style: ansiMono(
                      size: wide ? 24 : 21,
                      weight: FontWeight.w500,
                    ),
                  ),
                  TextSpan(
                    text: ' left',
                    style: ansiSans(size: 13.5, color: AnsiColors.muted),
                  ),
                ],
              ),
              key: ValueKey('feast-left-${task.id}'),
            ),
            ?action,
          ],
        ),
      ],
    );
  }
}

/// One thing a job needs, its amount first: `8 oz white mushrooms`.
class _Need extends StatelessWidget {
  const _Need({
    required this.line,
    required this.wide,
    this.forDish,
    super.key,
  });

  final FeastJobLine line;

  /// The dish it is for, when that needs saying.
  final String? forDish;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final style = ansiSans(size: wide ? 15 : 13.5, height: 1.25);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AnsiColors.paper,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(AnsiRadii.box),
      ),
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            if (line.said.isNotEmpty)
              TextSpan(
                text: '${line.said} ',
                style: ansiMono(
                  size: wide ? 14 : 12.5,
                  weight: FontWeight.w600,
                ),
              ),
            TextSpan(text: line.name),
            if (forDish case final dish?)
              TextSpan(
                text: ' · $dish',
                style: style.copyWith(color: AnsiColors.muted),
              ),
            if (line.optional)
              TextSpan(
                text: ' · optional',
                style: style.copyWith(color: AnsiColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

class FeastTickMark extends StatelessWidget {
  const FeastTickMark({required this.ticked, required this.size, super.key});

  final bool ticked;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: ticked ? AnsiColors.herb : AnsiColors.surface,
      shape: BoxShape.circle,
      border: Border.all(
        color: ticked ? AnsiColors.herb : AnsiColors.muted,
        width: 1.5,
      ),
    ),
    child: ticked
        ? Icon(FLucideIcons.check, size: size * 0.6, color: AnsiColors.surface)
        : null,
  );
}

/// The dish's colour down a row's edge, under its pattern.
class _BarPainter extends CustomPainter {
  const _BarPainter({required this.look});

  final FeastDishLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final hue = feastHueOf(look);
    canvas.drawRect(Offset.zero & size, Paint()..color = hue.solid);
    FeastPatternPainter(look.pattern, hue.patternOnSolid).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.look != look;
}

/// What is said between two rows, with its time.
class _Note extends StatelessWidget {
  const _Note({
    required this.icon,
    required this.text,
    required this.at,
    required this.fill,
    required this.ink,
    super.key,
  });

  final IconData icon;
  final String text;
  final int at;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(AnsiRadii.box),
    ),
    child: Row(
      children: [
        Icon(icon, size: 15, color: ink),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: ansiSans(size: 14, weight: FontWeight.w600, color: ink),
          ),
        ),
        const SizedBox(width: 9),
        Text(formatClock(at), style: ansiMono(size: 13, color: ink)),
      ],
    ),
  );
}
