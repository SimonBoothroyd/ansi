/// The Cook plan at the expanded band: the whole week as one schedule sheet, a
/// row per recipe against seven shared day columns.
///
/// Same view model, words ([SessionSpeech]), keep-window geometry
/// ([cookTrackDays]) and doors as the phone's cards; only the shape differs.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/week_shape.dart';
import '../../../shared/guarded_navigation.dart';
import '../../account/data/household_providers.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../recipes/domain/line_override.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import '../domain/cook_plan.dart';
import '../domain/leftovers.dart';
import 'batch_leftover_line.dart';
import 'cook_format.dart';
import 'cook_view_models.dart';
import 'made_ahead_section.dart';
import 'whole_batch_switch.dart';

/// The sheet's maximum width: the recipe column, seven days at 66 px and the
/// column of words.
const kCookSheetWidth = 1140.0;

/// The recipe and its week-level facts.
const _nameColumn = 330.0;

/// The sentences at the row's end: the sessions, and the notes in the margin.
const _saysColumn = 300.0;

const _columnGap = 24.0;

/// The keep band's height, and the height of a whole day cell — band, then the
/// `×N` under the tick.
const _bandHeight = 24.0;
const _trackHeight = 46.0;

class CookSheet extends ConsumerWidget {
  const CookSheet({required this.plan, super.key});

  final CookPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shape = ref.watch(weekShapeProvider);
    final weekStart = ref.watch(viewedWeekStartProvider);
    // The herb day is only a day of the week containing today; read off the day
    // provider, so a midnight re-fires it and nothing else does.
    final today = weekStart == ref.watch(currentWeekStartProvider)
        ? shape.offsetOf(ref.watch(todayProvider))
        : null;

    final rows = <Widget>[
      for (final recipe in plan.recipes) ...[
        // A recipe planned, demanded as a component and made ahead gets a row
        // for each, never summed.
        if (recipe.mealSessions.isNotEmpty) _MealRow(recipe: recipe),
        if (recipe.componentSessions.isNotEmpty)
          _BatchRow(recipe: recipe, sessions: recipe.componentSessions),
        if (recipe.madeAheadSessions.isNotEmpty)
          _BatchRow(recipe: recipe, sessions: recipe.madeAheadSessions),
      ],
      // What the plan could not scale: a named gap, never a ×1.
      for (final gap in plan.mealGaps) _GapRow(gap: mealGapSpeech(gap, shape)),
      for (final gap in plan.gaps) _GapRow(gap: componentGapSpeech(gap, shape)),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeadRow(weekStart: weekStart, shape: shape, today: today),
          const _Rule(),
          // The day verticals belong to the sheet, so they run behind every row
          // at once.
          Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _DayVerticalsPainter()),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, row) in rows.indexed) ...[
                    if (i > 0) const _Rule(),
                    row,
                  ],
                ],
              ),
            ],
          ),
          const _Rule(),
          const _TrackKey(),
        ],
      ),
    );
  }
}

/// The seven days, once, over the whole sheet. Today takes the herb tick above
/// its initials.
class _HeadRow extends StatelessWidget {
  const _HeadRow({
    required this.weekStart,
    required this.shape,
    required this.today,
  });

  final DateTime weekStart;
  final WeekShape shape;
  final int? today;

  @override
  Widget build(BuildContext context) {
    return _SheetRow(
      name: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            'RECIPE',
            style: ansiMono(
              size: 9,
              color: AnsiColors.muted,
              letterSpacing: 1.4,
            ),
          ),
        ),
      ),
      track: Row(
        children: [
          for (var day = 0; day < 7; day++)
            Expanded(
              child: Column(
                children: [
                  Container(
                    height: 2,
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 7),
                    color: today == day ? AnsiColors.herb : null,
                  ),
                  Text(
                    shape.labelShort(day).toUpperCase(),
                    style: ansiMono(
                      size: 9.5,
                      color: today == day ? AnsiColors.herb : AnsiColors.muted,
                      letterSpacing: 1.1,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      cookSheetDayNumber(weekStart, day),
                      style: ansiMono(
                        size: 9,
                        color: today == day
                            ? AnsiColors.herb
                            : AnsiColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      says: const SizedBox.shrink(),
      padding: const EdgeInsets.only(bottom: 9),
    );
  }
}

/// The sheet's one grid (name, track, words). Every row, the head included,
/// goes through it so the day columns align.
class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.name,
    required this.track,
    required this.says,
    this.padding = const EdgeInsets.fromLTRB(0, 20, 0, 20),
  });

  final Widget name;
  final Widget track;
  final Widget says;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: _nameColumn, child: name),
          const SizedBox(width: _columnGap),
          // The track takes what the pane leaves, so a narrower desk loses day
          // pitch and never the axis: 66 px at the cap, less below it.
          Expanded(child: track),
          const SizedBox(width: _columnGap),
          SizedBox(width: _saysColumn, child: says),
        ],
      ),
    );
  }
}

/// One recipe's meal batches: the row the Cook plan is mostly made of.
class _MealRow extends ConsumerWidget {
  const _MealRow({required this.recipe});

  final RecipeCookPlan recipe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shape = ref.watch(weekShapeProvider);
    final sessions = recipe.mealSessions;
    final edited = editsOf(
      ref.watch(viewedWeekOverridesProvider).asData?.value[recipe.recipeId] ??
          const [],
    ).isNotEmpty;
    final speeches = [
      for (final session in sessions)
        SessionSpeech.of(
          session,
          shape,
          weekStart: ref.watch(viewedWeekStartProvider),
          today: ref.watch(todayProvider),
        ),
    ];
    // The title carries the week it is cooking for, so the recipe page can
    // offer "Edit for this week" beside its own Edit, and the batch's amount,
    // so it opens scaled to what is cooked. Cook stays read-only.
    final weekKey = isoDateOf(ref.watch(viewedWeekStartProvider));

    return _SheetRow(
      name: _Name(
        title: recipe.title,
        facts: recipeSummaryLine(recipe, editedThisWeek: edited),
        onTap: () => context.pushOnce(
          recipePageRoute(
            recipe.recipeId,
            weekKey: weekKey,
            servings: cookTitleServings(sessions),
          ),
        ),
      ),
      track: CookTrack(
        rowKey: recipe.recipeId,
        days: cookTrackDays([
          for (final (i, session) in sessions.indexed)
            (
              sessionByTicks(
                session,
                ref.watch(viewedWeekStartProvider),
                ref.watch(todayProvider),
              ),
              speeches[i].trackScale,
            ),
        ]),
      ),
      says: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, session) in sessions.indexed) ...[
            if (i > 0) const SizedBox(height: 13),
            _Says(
              speech: speeches[i],
              // A cooked batch says what it left where its covers would be.
              left: speeches[i].cooked
                  ? BatchLeftoverLine(session: session)
                  : null,
              // What was made is fixed once it is cooked.
              onWholeBatch: speeches[i].cooked
                  ? null
                  : (whole) =>
                        chooseWholeBatch(context, ref, session, whole: whole),
            ),
            // What the batch will freeze, as on the phone.
            if (!speeches[i].cooked) BatchLeftoverLine(session: session),
            FromJarLines(session: session),
          ],
        ],
      ),
    );
  }
}

/// [sessions] of a recipe cooked in batches rather than for a meal: the same
/// row, denominated in batches, titled by the plans it answers, if any.
class _BatchRow extends ConsumerWidget {
  const _BatchRow({required this.recipe, required this.sessions});

  final RecipeCookPlan recipe;
  final List<CookSession> sessions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shape = ref.watch(weekShapeProvider);
    final parents = {for (final s in sessions) ...s.demandedBy}.toList();
    // The yield the batch math already used, off the recipe list that carries
    // it — stating the fact the arithmetic ran on, not fetching a new one.
    final denomination = ref
        .watch(recipeListProvider)
        .asData
        ?.value
        .where((r) => r.id == recipe.recipeId)
        .firstOrNull
        ?.yields
        .firstOrNull;
    final speeches = [
      for (final session in sessions)
        SessionSpeech.of(
          session,
          shape,
          denomination: denomination,
          weekStart: ref.watch(viewedWeekStartProvider),
          today: ref.watch(todayProvider),
        ),
    ];

    return _SheetRow(
      name: _Name(
        title: componentCardTitle(recipe.title, parents),
        facts: componentSummaryLine(recipe),
        onTap: () => context.pushOnce(
          recipePageRoute(
            recipe.recipeId,
            // A sub-recipe's own optional lines are picked on its page.
            weekKey: isoDateOf(ref.read(viewedWeekStartProvider)),
            servings: cookTitleServings(sessions),
            batches: cookTitleBatches(sessions),
          ),
        ),
      ),
      track: CookTrack(
        rowKey: sessions.first.isMadeAhead
            ? '${recipe.recipeId}-ahead'
            : '${recipe.recipeId}-component',
        days: cookTrackDays([
          for (final (i, session) in sessions.indexed)
            (session, speeches[i].trackScale),
        ]),
      ),
      says: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, speech) in speeches.indexed) ...[
            if (i > 0) const SizedBox(height: 13),
            _Says(speech: speech),
            FromJarLines(session: sessions[i]),
          ],
        ],
      ),
    );
  }
}

/// Something the plan could not scale: the days a batch is wanted, no scale
/// anywhere, and a door to each place its fix lives.
class _GapRow extends StatelessWidget {
  const _GapRow({required this.gap});

  final GapSpeech gap;

  @override
  Widget build(BuildContext context) {
    return _SheetRow(
      name: _Name(title: gap.title, facts: gap.reason),
      track: CookTrack(
        rowKey: '${gap.recipeId}-gap',
        days: cookTrackDaysForGap(gap.days),
      ),
      says: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  gap.when,
                  style: ansiMono(size: 10, color: AnsiColors.herbDeep),
                ),
              ),
              Text(
                'no scale',
                style: ansiMono(size: 10, color: AnsiColors.aging),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              gap.covers,
              style: ansiMono(
                size: 9.5,
                color: AnsiColors.muted,
              ).copyWith(height: 1.45),
            ),
          ),
          _MarginNote(gap.headline),
          for (final fix in gap.fixes)
            _MarginDoor(
              label: fix.label,
              onTap: () => context.pushOnce(fix.location),
            ),
        ],
      ),
    );
  }
}

/// The recipe and its week-level facts, the title being the door back to the
/// recipe the row derives from.
class _Name extends StatelessWidget {
  const _Name({required this.title, required this.facts, this.onTap});

  final String title;
  final String facts;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Text(
            title,
            style: ansiSerif(size: AnsiType.row).copyWith(height: 1.2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Text(
            facts,
            style: ansiMono(size: 9.5, color: AnsiColors.muted),
          ),
        ),
      ],
    );
  }
}

/// One session's sentences at the row's end — the cook day with its scale, the
/// covers line (or, once cooked, what it [left]), and the exact-or-whole
/// switch where the batch is fractional.
class _Says extends StatelessWidget {
  const _Says({required this.speech, this.left, this.onWholeBatch});

  final SessionSpeech speech;

  /// What a cooked batch left, said in place of its covers line.
  final Widget? left;

  final ValueChanged<bool>? onWholeBatch;

  @override
  Widget build(BuildContext context) {
    final onWholeBatch = this.onWholeBatch;
    final choice = onWholeBatch == null ? null : speech.wholeBatch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (speech.cooked) ...[
              const Icon(FLucideIcons.check, size: 11, color: AnsiColors.herb),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(
                // The switch states the scale when there is a choice of two.
                choice == null && speech.scaleShown
                    ? '${speech.when} ${speech.scale}'
                    : speech.when,
                style: ansiMono(size: 10, color: AnsiColors.herbDeep),
              ),
            ),
          ],
        ),
        left ??
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                speech.covers,
                style: ansiMono(
                  size: 9.5,
                  color: AnsiColors.muted,
                ).copyWith(height: 1.45),
              ),
            ),
        // The word a demanding line was written in, showing its work —
        // `3 blob → 45 g → 0.15 of a batch`. One per demand that said one.
        for (final word in speech.words)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              word,
              style: ansiMono(
                size: 9.5,
                color: AnsiColors.herbDeep,
              ).copyWith(height: 1.45),
            ),
          ),
        if (choice != null && onWholeBatch != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: WholeBatchSwitch(
              exact: choice.exact,
              whole: choice.whole,
              wholeShown: speech.wholeBatchShown,
              onChanged: onWholeBatch,
              dense: true,
            ),
          ),
      ],
    );
  }
}

/// A gap's problem in the row's margin: the words behind a 2 px amber rule
/// instead of inside a box, because nothing on this sheet is enclosed.
class _MarginNote extends StatelessWidget {
  const _MarginNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 13),
    // Nothing above bounds these rows' height, so the rule's height is measured
    // from the text.
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: 2, child: ColoredBox(color: AnsiColors.aging)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: ansiMono(
                size: 9.5,
                color: AnsiColors.cautionInk,
              ).copyWith(height: 1.5),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A door under a margin note: one place a component gap's fix lives.
class _MarginDoor extends StatelessWidget {
  const _MarginDoor({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 9, left: 11),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // A long parent's title wraps rather than running out of the margin.
          Flexible(
            child: Text(
              label,
              style: ansiMono(size: 9.5, color: AnsiColors.herbDeep),
            ),
          ),
          const SizedBox(width: 3),
          const Icon(
            FLucideIcons.chevronRight,
            size: 12,
            color: AnsiColors.herbDeep,
          ),
        ],
      ),
    ),
  );
}

/// One recipe's seven days: a flex cell per day, so the day a mark sits in is
/// the day the head names above it at any pane width.
class CookTrack extends StatelessWidget {
  const CookTrack({required this.rowKey, required this.days, super.key});

  /// What the cells are keyed by — the recipe, and which of its two
  /// denominations this row is.
  final String rowKey;

  /// The seven days, from [cookTrackDays].
  final List<CookTrackDay> days;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _trackHeight,
    child: Row(
      children: [
        for (final (day, marks) in days.indexed)
          Expanded(
            child: CookTrackCell(
              key: ValueKey('cook-track-$rowKey-$day'),
              marks: marks,
            ),
          ),
      ],
    ),
  );
}

/// One day of one row's track: the band it keeps through, the tick it is cooked
/// on, and the dot of a meal that eats from it.
class CookTrackCell extends StatelessWidget {
  const CookTrackCell({required this.marks, super.key});

  final CookTrackDay marks;

  @override
  Widget build(BuildContext context) {
    final scale = marks.cookScale;
    return Stack(
      children: [
        if (marks.keeps)
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _bandHeight,
            child: ColoredBox(color: AnsiColors.herbSoft),
          ),
        if (marks.dot != CookTrackDot.none)
          Positioned.fill(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: marks.dot == CookTrackDot.pastWindow
                        ? AnsiColors.aging
                        : AnsiColors.herb,
                  ),
                ),
              ),
            ),
          ),
        if (scale != null || marks.unscaled)
          Positioned.fill(
            child: Row(
              children: [
                // The tick stands a little into the day: an edge would read as
                // the boundary between two days.
                const Spacer(flex: 42),
                Expanded(
                  flex: 58,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 2,
                        height: _bandHeight,
                        color: marks.unscaled
                            ? AnsiColors.aging
                            : AnsiColors.herb,
                      ),
                      if (scale != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            scale,
                            maxLines: 1,
                            style: ansiMono(
                              size: 9.5,
                              color: AnsiColors.herbDeep,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The faint day boundaries behind every row. Reads the sheet's own geometry so
/// the lines land where the flex cells divide.
class _DayVerticalsPainter extends CustomPainter {
  const _DayVerticalsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const left = _nameColumn + _columnGap;
    final right = size.width - _saysColumn - _columnGap;
    if (right <= left) return;
    final pitch = (right - left) / 7;
    final paint = Paint()..color = AnsiColors.line;
    for (var day = 1; day < 7; day++) {
      final x = left + pitch * day;
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DayVerticalsPainter old) => false;
}

/// The sheet's hairline: the head from the rows, a row from the next, and the
/// last row from the key under it.
class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: AnsiColors.line, child: SizedBox(height: 1));
}

/// What the marks mean, once, under the sheet — the convention the track is
/// read with, stated instead of learned.
class _TrackKey extends StatelessWidget {
  const _TrackKey();

  @override
  Widget build(BuildContext context) {
    final label = ansiMono(size: 9, color: AnsiColors.muted);
    return Padding(
      padding: const EdgeInsets.only(left: _nameColumn + _columnGap, top: 14),
      child: Row(
        children: [
          Container(width: 2, height: 11, color: AnsiColors.herb),
          const SizedBox(width: 6),
          Text('cook', style: label),
          const SizedBox(width: 18),
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AnsiColors.herb,
            ),
          ),
          const SizedBox(width: 6),
          Text('eaten', style: label),
          const SizedBox(width: 18),
          Container(width: 16, height: 9, color: AnsiColors.herbSoft),
          const SizedBox(width: 6),
          Text('keeps', style: label),
          const SizedBox(width: 18),
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AnsiColors.aging,
            ),
          ),
          const SizedBox(width: 6),
          Text('past the window', style: label),
        ],
      ),
    );
  }
}
