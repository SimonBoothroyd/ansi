/// *Steps*: the plan as a list you cook from, and what its page opens on.
///
/// Every job in start order, whichever dish it is for, one full-width row
/// each: when, which dish, where and for how long, the instruction in full
/// (no line limit, never an ellipsis), and under it what it needs, amounts
/// first. A row is as tall as its words, so unlike the lanes a two-minute job
/// reads as well as an hour's. Between the rows: the oven coming on or
/// changing, a stretch with nothing to do, and the table.
///
/// On the feast's day a tap ticks a job off and a second undoes it; a ticked
/// row stays where it is, at the same height, so nothing moves under a
/// finger.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_ingredients.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_timeline.dart';
import '../domain/home_kitchen.dart';
import 'feast_dish_palette.dart';
import 'feast_timeline_lanes.dart' show FeastTimelineMarks;

/// The shortest stretch with nothing to do that the list says.
const kFeastStepsShortestGap = 5;

class FeastStepsList extends StatelessWidget {
  const FeastStepsList({
    required this.timeline,
    required this.ingredients,
    required this.marks,
    this.onRecipe,
    this.kitchen,
    this.nextKey,
    this.wide = false,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastIngredients ingredients;
  final FeastTimelineMarks marks;

  /// Opens a job's recipe, at the step it comes from; null for a job whose
  /// recipe is not here.
  final VoidCallback? Function(FeastTask task)? onRecipe;

  /// The home's kitchen, for an oven place's shelf.
  final HomeKitchen? kitchen;

  /// Put on the first job not done, for the page to open at.
  final Key? nextKey;

  /// Read from a counter rather than a hand: larger words.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    // The timeline's dishes hold every task, each in start order.
    final tasks = [
      for (final dish in timeline.dishes) ...timeline.dishTasks(dish),
    ]..sort(_byStart);
    final next = tasks.where((t) => !_isDone(t)).firstOrNull;
    final notes = _notes()..sort((a, b) => a.at.compareTo(b.at));

    final children = <Widget>[];
    var n = 0;
    for (final t in tasks) {
      while (n < notes.length && notes[n].at <= t.start) {
        children.add(notes[n++].note);
      }
      final row = _Step(
        key: ValueKey('feast-step-${t.id}'),
        task: t,
        timeline: timeline,
        marks: marks,
        place: timeline.placeOf(t, kitchen: kitchen),
        needs: ingredients.forTask(t.id),
        onRecipe: onRecipe?.call(t),
        done: _isDone(t),
        wide: wide,
      );
      children.add(
        identical(t, next) ? KeyedSubtree(key: nextKey, child: row) : row,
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

  /// Ticked off, or something cooking by itself whose time has gone.
  bool _isDone(FeastTask t) =>
      marks.isTicked(t) || (t.kind == FeastTaskKind.passive && marks.isPast(t));

  /// What is said between the rows, and when.
  List<({int at, Widget note})> _notes() => [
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
    for (final gap in timeline.freeTime())
      if (gap.minutes >= kFeastStepsShortestGap)
        (
          at: gap.start,
          note: _Note(
            key: ValueKey('feast-steps-free-${gap.start}'),
            icon: FLucideIcons.coffee,
            text: '${gap.minutes} min free',
            at: gap.start,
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

int _byStart(FeastTask a, FeastTask b) {
  final s = a.start.compareTo(b.start);
  return s != 0 ? s : a.end.compareTo(b.end);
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

class _Step extends StatelessWidget {
  const _Step({
    required this.task,
    required this.timeline,
    required this.marks,
    required this.place,
    required this.needs,
    required this.done,
    required this.wide,
    this.onRecipe,
    super.key,
  });

  final FeastTask task;
  final FeastTimeline timeline;
  final FeastTimelineMarks marks;
  final String? place;
  final List<FeastJobLine> needs;
  final bool done;
  final bool wide;
  final VoidCallback? onRecipe;

  @override
  Widget build(BuildContext context) {
    final look = timeline.lookOf(task.dish);
    final hue = feastHueOf(look);
    final alone = task.kind == FeastTaskKind.passive;
    final ticked = marks.isTicked(task);
    final now = marks.now;
    final late = !alone && !ticked && marks.isPast(task);
    final due = !done && now != null && task.start <= now && now < task.end;
    final clash = marks.clashes.contains(task.id);
    final edge = late || clash
        ? AnsiColors.aging
        : due
        ? AnsiColors.herb
        : AnsiColors.line;
    final small = ansiSans(size: wide ? 13.5 : 12.5, color: AnsiColors.muted);
    final where = [
      ?place,
      if (task.minutes > 0) feastStepLength(task.minutes),
      if (alone) 'till ${formatClock(task.end)}',
    ].join(' · ');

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
          if (where.isNotEmpty) TextSpan(text: ' · $where'),
          if (late)
            TextSpan(
              text: ' · late',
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
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onRecipe case final open?)
          FTappable(
            key: ValueKey('feast-recipe-${task.id}'),
            behavior: HitTestBehavior.opaque,
            semanticsLabel: 'Recipe, ${timeline.dishTitle(task.dish)}',
            onPress: open,
            child: Padding(
              padding: EdgeInsets.only(top: top, bottom: 3, right: 12),
              child: line,
            ),
          )
        else
          Padding(
            padding: EdgeInsets.only(top: top, bottom: 3),
            child: line,
          ),
        Text(
          task.label,
          style: marks.struck(
            task,
            ansiSans(
              size: wide ? 19 : 16.5,
              weight: alone ? FontWeight.w500 : FontWeight.w600,
              height: 1.28,
            ),
          ),
        ),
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
      ],
    );

    final row = Container(
      decoration: BoxDecoration(
        color: alone ? hue.tint : AnsiColors.surface,
        border: Border.all(
          color: edge,
          width: late || due || clash ? 2 : 1,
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
                    child: Text(
                      formatClock(task.start),
                      maxLines: 1,
                      softWrap: false,
                      style: ansiMono(
                        size: wide ? 17 : 14,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Expanded(child: words),
                  const SizedBox(width: 10),
                  Padding(
                    padding: EdgeInsets.only(top: top),
                    child: marks.onTap != null
                        ? _Tick(ticked: ticked, size: wide ? 30 : 26)
                        : alone
                        ? Icon(
                            task.station == null
                                ? FLucideIcons.hourglass
                                : FLucideIcons.flame,
                            size: 16,
                            color: hue.onTint,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Opacity(opacity: done ? 0.45 : 1, child: marks.tappable(task, row));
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

class _Tick extends StatelessWidget {
  const _Tick({required this.ticked, required this.size});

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
