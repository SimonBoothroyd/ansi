/// Display formatting for the Cook screen — pure Dart (no widgets), so the
/// batch-plan copy and the week strip's geometry are unit-testable.
library;

import 'dart:math' as math;

import '../../../core/units/number_format.dart';
import '../../../core/units/portions.dart';
import '../../../core/week_shape.dart';
import '../../../shared/format.dart';
import '../../../shared/week_strip_days.dart';
import '../../planning/domain/planning.dart' show mealSlotRank;
import '../../planning/presentation/week_variant_format.dart';
import '../../recipes/domain/component_math.dart';
import '../../recipes/presentation/component_format.dart';
import '../../recipes/presentation/recipe_editor_landing.dart';
import '../domain/cook_plan.dart';
import '../domain/leftovers.dart';
import 'leftover_format.dart' show leftoverWarningWords;
import 'made_batch_format.dart';

/// The batch multiplier, e.g. `×1`, `×1.5`, `×0.75`.
String formatScale(double factor) => '×${formatAmount(factor)}';

/// The week menu row's trailing label on the Cook tab: `2 cooks` / `1 cook` /
/// `nothing to cook`.
String formatCookCount(int sessions) => switch (sessions) {
  0 => 'nothing to cook',
  1 => '1 cook',
  _ => '$sessions cooks',
};

/// A meal batch's size as a cook acts on it: whole batches as `×2`, a part
/// batch as the portions it makes (`1¾ portions`). Of a serves-4 recipe, `1¾`
/// is `×0.44`, which is the arithmetic and not a number anybody cooks.
String batchSize(double factor, double portions) => _isWhole(factor)
    ? formatScale(factor.roundToDouble())
    : formatPortions(portions);

/// [batchSize] for a day of the wide sheet's track, a day sixty-odd pixels
/// wide: a part batch's portions go without their noun (`1¾`).
String batchTick(double factor, double portions) => _isWhole(factor)
    ? formatScale(factor.roundToDouble())
    : formatFraction(portions);

bool _isWhole(double factor) => (factor - factor.round()).abs() < 1e-9;

/// The two sides of the exact-or-whole-batch switch for a fractional session:
/// `1¾ portions` and `×1 whole batch`. The exact side is said in the portions
/// planned ([batchSize]), never its factor. The side chosen is the cooking's
/// ([CookSession.wholeBatch]): the shop buys it and the spare is left over.
({String exact, String whole}) wholeBatchChoice(
  WholeBatchNudge nudge, {
  required double plannedPortions,
}) => (
  exact: formatPortions(plannedPortions),
  whole: '×${nudge.factor} whole batch',
);

/// The servings a Cook title opens its recipe page at: the batch it names —
/// the first of [sessions] not cooked yet, else the last — as servings of the
/// recipe. [CookSession.scaleFactor] times its servings, so a whole batch
/// opens whole and a component batch at its batches. Null with no sessions, and
/// for a recipe with no servings to say it in ([cookTitleBatches]).
double? cookTitleServings(List<CookSession> sessions) {
  final session = _titleSession(sessions);
  final base = session?.servingsBase;
  return base == null ? null : session!.scaleFactor * base;
}

/// The batches a Cook title opens its recipe page at, for a recipe that says no
/// servings. Null for one that does ([cookTitleServings]).
double? cookTitleBatches(List<CookSession> sessions) {
  final session = _titleSession(sessions);
  return session == null || session.servingsBase != null
      ? null
      : session.scaleFactor;
}

CookSession? _titleSession(List<CookSession> sessions) =>
    sessions.where((s) => !wasCooked(s)).firstOrNull ?? sessions.lastOrNull;

/// The recipe card's summary line: the portions the week's own meals plan,
/// plus shelf life ("4 portions across the week · keeps 4 d"). A pot's
/// later-week meals and what a cooking made beyond the plan are its
/// sessions' to say, never counted here twice. A recipe the week varies
/// appends one clause and nothing else.
String recipeSummaryLine(RecipeCookPlan recipe, {bool editedThisWeek = false}) {
  final parts = <String>[
    '${formatPortions(recipe.portionsThisWeek)} across the week',
  ];
  final keeps = recipe.keepsForDays;
  if (keeps != null) parts.add('keeps $keeps d');
  if (recipe.freezable) parts.add('freezable');
  if (editedThisWeek) parts.add(kEditedForThisWeek);
  return parts.join(' · ');
}

/// A session's "covers …" line, ending with the portion count. Collapses the
/// slot when every covered meal shares one ("Tue + Sat dinner"); a meal of
/// the next week reads "Sat + next Thu dinner". With [spare]
/// (the whole batch on screen) it ends with the portions left over instead:
/// "covers Mon dinner · 2¼ portions spare".
String coversLine(CookSession session, WeekShape shape, {double? spare}) {
  // A component session covers no meals, so the line names the plans it serves.
  if (session.isMadeAhead) return madeAheadLine(session);
  if (session.isComponent) return 'covers ${session.demandedBy.join(' + ')}';

  return _coversMeals(
    session.covers,
    shape,
    spare == null
        ? formatPortions(session.totalPortions)
        : '${formatPortions(spare)} spare',
  );
}

String _coversMeals(
  List<CoveredMeal> covers,
  WeekShape shape,
  String portions,
) {
  final slots = {for (final m in covers) m.mealSlot.toLowerCase()};

  // A meal of the next week picked from this cooking is `next Thu`.
  String day(int d) =>
      d > 6 ? 'next ${shape.labelShort(d - 7)}' : shape.labelShort(d);
  if (slots.length == 1) {
    // Distinct days, one shared slot.
    final days = (<int>{
      for (final m in covers) m.dayOfWeek,
    }.toList()..sort()).map(day).join(' + ');
    return 'covers $days ${slots.first} · $portions';
  }
  final meals = covers
      .map((m) => '${day(m.dayOfWeek)} ${m.mealSlot.toLowerCase()}')
      .join(' + ');
  return 'covers $meals · $portions';
}

// --- Meals eaten from an earlier week's cooking ------------------------------

/// Where a meal of this week eats from a cooking an earlier week bought.
enum EarlierSource {
  /// From the fridge, inside its fridge date.
  fridge,

  /// From the freezer, past it.
  freezer,

  /// Nobody ticked the cooking's earlier meals, so this meal cooks it,
  /// with nothing bought again.
  cookIt,
}

/// One meal of this week eaten from a cooking an earlier week bought: Cook
/// lists it as one line ([earlierMealLine]), never as a card. Its `warning`
/// is the Week tag's, judged with every pot of its dish.
typedef EarlierMeal = ({
  String title,
  int day,
  String slot,
  EarlierSource source,
  LeftoverWarning? warning,
});

/// This week's meals of cookings bought in an earlier week
/// ([CookPlan.eatenFromEarlier]), in day order, each with where it eats from
/// on [today]: a meal [judged] from the freezer reads `from the freezer`; one
/// that has become its cooking's cook day (nobody ticked the earlier meals)
/// reads `cook it`.
List<EarlierMeal> earlierMealsOf(
  CookPlan plan, {
  required DateTime weekStart,
  required DateTime today,
  Map<String, LeftoverMeal> judged = const {},
}) {
  final meals = <EarlierMeal>[];
  for (final MapEntry(key: id, value: host) in plan.eatenFromEarlier.entries) {
    final meal = host.covers.where((m) => m.entryId == id).firstOrNull;
    if (meal == null) continue;
    final day = meal.dayOfWeek;
    final cooksIt =
        !wasCooked(host) && cookDayOf(host, weekStart, today) == day;
    final place = judged[id]?.place;
    meals.add((
      title: host.recipeTitle,
      day: day,
      slot: meal.mealSlot,
      warning: cooksIt ? null : judged[id]?.warning,
      source: cooksIt
          ? EarlierSource.cookIt
          : place == LeftoverPlace.freezer ||
                (place == null && host.frozenDays.contains(day))
          ? EarlierSource.freezer
          : EarlierSource.fridge,
    ));
  }
  return meals..sort((a, b) {
    final d = a.day.compareTo(b.day);
    if (d != 0) return d;
    final slot = mealSlotRank(a.slot).compareTo(mealSlotRank(b.slot));
    return slot != 0 ? slot : a.title.compareTo(b.title);
  });
}

/// `Beef Ragù · Thu · from the freezer`, `· from the fridge`, `· cook it`.
/// A meal the household's pots cannot cover says so after it, in amber
/// ([earlierMealWarning]).
String earlierMealLine(EarlierMeal meal, WeekShape shape) {
  final from = switch (meal.source) {
    EarlierSource.fridge => 'from the fridge',
    EarlierSource.freezer => 'from the freezer',
    EarlierSource.cookIt => 'cook it',
  };
  return '${meal.title} · ${shape.labelShort(meal.day)} · $from';
}

/// `not enough left`, `past its date`: what follows [earlierMealLine], as
/// the Week's tag says it. Null when the meal is covered.
String? earlierMealWarning(EarlierMeal meal) => switch (meal.warning) {
  final warning? => leftoverWarningWords(warning),
  null => null,
};

// --- Component sessions and gaps ---------------------------------------------

/// A component card's title: *"Romesco Aioli · for Sausage Sliders"* — the
/// sub-recipe, and the planned recipes whose lines called for it.
String componentCardTitle(String recipeTitle, List<String> parents) =>
    parents.isEmpty ? recipeTitle : '$recipeTitle · for ${parents.join(' + ')}';

/// A component card's summary line: the shelf-life facts the derived session
/// inherits (they are the sub-recipe's OWN, not the parent's). Empty when it
/// states none.
String componentSummaryLine(RecipeCookPlan recipe) => [
  if (recipe.keepsForDays != null) 'keeps ${recipe.keepsForDays} d',
  if (recipe.freezable) 'freezable',
].join(' · ');

/// The batch scale a component session reads: "×0.25 batch".
String componentScaleLabel(CookSession session) =>
    '${formatScale(session.batchesToCook ?? 0)} batch';

/// The day a component batch has to be ready BY — its demanding parents' cook
/// days, which is why the tile reads "Cook by Sat" and not "Cook Sat".
String componentWhenLabel(Iterable<int> days, WeekShape shape) {
  final sorted = days.toSet().toList()..sort();
  if (sorted.isEmpty) return 'Cook by';
  return 'Cook by ${sorted.map(shape.labelShort).join(' + ')}';
}

/// A component session's "covers …" line: "covers Sausage Sliders · cook Sat —
/// makes 1 cup, you need 0.25". [denomination] is the target's first stated
/// yield; null drops the closing clause.
String componentCoversLine(
  CookSession session,
  WeekShape shape, {
  YieldDenomination? denomination,
}) {
  final days = (session.demands.map((d) => d.cookDay).toSet().toList()..sort())
      .map(shape.labelShort)
      .join(' + ');
  final head = 'covers ${session.demandedBy.join(' + ')} · cook $days';
  if (denomination == null) return head;
  final batches = session.batchesToCook ?? 0;
  return '$head · ${yieldText(denomination)}, '
      'you need ${formatQuantity(batches)}';
}

/// The gap card's summary line: the reason, in three or four words. The card
/// has no scale to inherit shelf-life facts for.
String gapSummaryLine(ComponentGap gap) => gapReasonShort(gap.reason);

/// The reason in three or four words, for the card's summary line.
String gapReasonShort(UnresolvedComponentAmount reason) => switch (reason) {
  ComponentAmountMissing() => 'no amount on the line',
  ComponentYieldMissing() => 'yield not set',
  ComponentMeasureMissing() => 'its measure is gone',
  ComponentFamilyMismatch() => 'yield in another family',
  ComponentCycle() => 'used inside itself',
};

/// The gap card's "covers …" line: "covers Sausage Sliders · cook Sat — the
/// line asks for 0.25 cup".
///
/// The closing clause quotes the demanding line unscaled and unconverted. It is
/// dropped for a numberless line ([ComponentAmountMissing]) and for a line
/// whose word has gone ([ComponentMeasureMissing]). With several demanding
/// parents each clause names its own.
String gapCoversLine(ComponentGap gap, WeekShape shape) {
  final days = (gap.demandedBy.map((d) => d.cookDay).toSet().toList()..sort())
      .map(shape.labelShort)
      .join(' + ');
  final parents = gap.demandedBy.map((d) => d.title).toSet().join(' + ');
  final head = 'covers $parents · cook $days';

  String said(ComponentDemandSource d) =>
      componentAmountText(d.quantity, d.unit, measureLabel: d.measureLabel);

  final asks = [
    for (final d in gap.demandedBy)
      if (d.quantity != null && !(d.saysAMeasure && d.measureLabel == null)) d,
  ];
  if (asks.isEmpty) return head;
  if (gap.demandedBy.length == 1) {
    return '$head · the line asks for ${said(asks.single)}';
  }
  final clauses = asks.map((d) => '${d.title} asks for ${said(d)}').join(' · ');
  return '$head · $clauses';
}

/// The warn state's headline — *"Romesco Aioli doesn't say how much it
/// makes"*. It names the thing to fix, never the failure.
String gapHeadline(ComponentGap gap) => switch (gap.reason) {
  ComponentYieldMissing() => '${gap.title} doesn’t say how much it makes',
  ComponentFamilyMismatch() =>
    '${gap.title}’s yield can’t answer this line’s unit',
  ComponentAmountMissing() =>
    'The line doesn’t say how much ${gap.title} it needs',
  ComponentMeasureMissing() =>
    'The line says a measure ${gap.title} hasn’t got any more',
  ComponentCycle() => '${gap.title} is used inside itself',
};

/// One way to the fix for a gap: what the button says and the editor
/// location it opens, landed on the fix.
typedef GapFix = ({String label, String location});

/// Everything a gap card says, gathered once so the phone's card and the wide
/// sheet's row print the same words: a sub-recipe the plan could not derive
/// ([componentGapSpeech]), or a planned recipe with no servings to scale by
/// ([mealGapSpeech]).
typedef GapSpeech = ({
  String recipeId,
  String title,

  /// The reason, in three or four words.
  String reason,

  /// The days a batch is wanted, and how the card says them.
  List<int> days,
  String when,
  String covers,
  String headline,
  List<GapFix> fixes,
});

GapSpeech componentGapSpeech(ComponentGap gap, WeekShape shape) {
  final days = [for (final d in gap.demandedBy) d.cookDay];
  return (
    recipeId: gap.recipeId,
    title: componentCardTitle(
      gap.title,
      gap.demandedBy.map((d) => d.title).toSet().toList(),
    ),
    reason: gapSummaryLine(gap),
    days: days,
    when: componentWhenLabel(days, shape),
    covers: gapCoversLine(gap, shape),
    headline: gapHeadline(gap),
    fixes: gapFixes(gap),
  );
}

/// *Garam Masala doesn't say how many it serves*: its meals ask for portions,
/// and nothing says how many the recipe makes.
GapSpeech mealGapSpeech(MealGap gap, WeekShape shape) => (
  recipeId: gap.recipeId,
  title: gap.title,
  reason: 'servings not set',
  days: gap.days,
  when: 'Cook ${gap.days.map(shape.labelShort).join(' + ')}',
  covers: _coversMeals(gap.meals, shape, formatPortions(gap.portions)),
  headline: '${gap.title} doesn’t say how many it serves',
  // Serves is at the top of the editor, so it needs no landing of its own.
  fixes: [
    (label: 'Set the servings', location: recipeEditorLocation(gap.recipeId)),
  ],
);

/// The buttons a gap card carries, one per place its fix lives. A missing or
/// unanswerable yield is fixed on the sub-recipe's MAKES; a missing amount, a
/// measure that has gone, or a cycle is fixed on the line that names it, one
/// button per recipe holding such a line (the first line when it holds more).
List<GapFix> gapFixes(ComponentGap gap) => switch (gap.reason) {
  ComponentYieldMissing() || ComponentFamilyMismatch() => [
    (
      label: 'Set the yield',
      location: recipeEditorLocation(
        gap.recipeId,
        landing: const LandOnMakes(),
      ),
    ),
  ],
  ComponentAmountMissing() ||
  ComponentMeasureMissing() ||
  ComponentCycle() => _lineFixes(gap),
};

List<GapFix> _lineFixes(ComponentGap gap) {
  final seen = <String>{};
  return [
    for (final source in gap.demandedBy)
      if (seen.add(source.lineRecipeId))
        (
          label: 'Fix the line in ${source.lineRecipeTitle}',
          location: recipeEditorLocation(
            source.lineRecipeId,
            landing: LandOnLine(source.lineId),
          ),
        ),
  ];
}

/// The geometry of a session's freshness on the week's axis (day coordinates
/// 0..6), which the week strip ([stripDays]) and the wide sheet's track draw.
///
/// From the cook day a fresh window runs for the fridge shelf life; a freezable
/// session reaches a later meal from the freezer, otherwise a "gone" tail runs
/// to the week's last day.
class CookTimelineSpec {
  const CookTimelineSpec({
    required this.cookDay,
    required this.coveredDays,
    required this.freshTo,
    required this.frozenTo,
    required this.hasGone,
    this.frozenDays = const [],
  });

  factory CookTimelineSpec.of(CookSession session) {
    final cookDay = session.cookDay;
    final covered = session.coveredDays;
    final keeps = session.keepsForDays;

    // Unknown shelf life: green simply spans from the cook day to the last
    // meal (never invent an expiry), no frozen or gone tail.
    if (keeps == null) {
      final last = math.max(session.lastCoveredDay, cookDay).toDouble();
      return CookTimelineSpec(
        cookDay: cookDay,
        coveredDays: covered,
        freshTo: last,
        frozenTo: last,
        hasGone: false,
      );
    }

    // The fridge window end, clamped to the week's last day.
    final windowEnd = math.min(cookDay + keeps, 6).toDouble();
    if (session.hasFreezerRescue) {
      // Amber from the fridge edge out to the last frozen meal.
      final frozenTo = math.min(session.frozenDays.last, 6).toDouble();
      return CookTimelineSpec(
        cookDay: cookDay,
        coveredDays: covered,
        freshTo: windowEnd,
        frozenTo: windowEnd < frozenTo ? frozenTo : windowEnd,
        hasGone: false,
        frozenDays: session.frozenDays,
      );
    }
    return CookTimelineSpec(
      cookDay: cookDay,
      coveredDays: covered,
      freshTo: windowEnd,
      frozenTo: windowEnd,
      // A hatched tail runs to the week's end when the window closes first.
      hasGone: windowEnd < 6,
    );
  }

  /// The day the batch is cooked (0..6 from the week's first day) — the solid
  /// marker.
  final int cookDay;

  /// The days a meal is eaten from this batch — the markers.
  final List<int> coveredDays;

  /// Day coordinate where the green fresh window ends.
  final double freshTo;

  /// Day coordinate where the blue frozen tail ends (== [freshTo] when the
  /// session doesn't lean on the freezer).
  final double frozenTo;

  /// Whether a hatched "gone" tail runs from [frozenTo] to the week's end.
  final bool hasGone;

  /// The covered days past the fridge window, reached from the freezer.
  final List<int> frozenDays;

  /// This geometry with its keep window ending the day before [nextCook],
  /// the dish's next cook: a batch not cooked yet keeps nothing for the days
  /// another pot is cooked to cover, and is not gone then either.
  CookTimelineSpec endingBefore(int nextCook) {
    final last = (nextCook - 1).toDouble();
    if (nextCook <= cookDay || freshTo <= last) return this;
    return CookTimelineSpec(
      cookDay: cookDay,
      coveredDays: coveredDays,
      freshTo: last,
      frozenTo: frozenTo < last ? frozenTo : last,
      hasGone: false,
      frozenDays: frozenDays,
    );
  }

  /// The seven days of the week strip: the cook day cooked, the window's days
  /// keeping, each frozen meal's day frozen, the hatch after a window that
  /// closes first, and a dot on every covered day. [thisMeal] is the day the
  /// screen is about, outlined. [eats] replaces [coveredDays] as the dots,
  /// for a strip drawn before a meal is placed.
  List<WeekStripDay> stripDays({int? thisMeal, Iterable<int>? eats}) {
    final dots = (eats ?? coveredDays).toSet();
    return [
      for (var day = 0; day < 7; day++)
        WeekStripDay(
          fill: day == cookDay
              ? WeekStripFill.cooked
              : frozenDays.contains(day)
              ? WeekStripFill.frozen
              : day > cookDay && day <= freshTo
              ? WeekStripFill.keeps
              : hasGone && day > frozenTo
              ? WeekStripFill.gone
              : WeekStripFill.none,
          eats: dots.contains(day),
          thisMeal: day == thisMeal,
        ),
    ];
  }
}

/// The geometry of each of one dish's meal [sessions], in their order. A
/// batch not cooked yet keeps only until the dish's next cook
/// ([CookTimelineSpec.endingBefore]): `Cook Fri` does not tint Saturday
/// when Saturday is another pot's cook day. A cooked batch's window is what
/// its leftovers really keep, so it stands.
List<CookTimelineSpec> timelinesOf(List<CookSession> sessions) => [
  for (final s in sessions)
    switch ([
      for (final o in sessions)
        if (!identical(o, s) && o.cookDay > s.cookDay) o.cookDay,
    ]) {
      final later when later.isNotEmpty && !wasCooked(s) => CookTimelineSpec.of(
        s,
      ).endingBefore(later.reduce(math.min)),
      _ => CookTimelineSpec.of(s),
    },
];

/// The week strip for every meal batch of one dish, merged into one row.
List<WeekStripDay> stripDaysOfAll(
  Iterable<CookSession> sessions, {
  int? thisMeal,
}) => mergeStripDays([
  for (final spec in timelinesOf(sessions.toList()))
    spec.stripDays(thisMeal: thisMeal),
]);

/// Everything one cook session says, gathered once so the phone's tile and the
/// desk's row print the same words.
class SessionSpeech {
  const SessionSpeech({
    required this.when,
    required this.scale,
    required this.scaleShown,
    required this.trackScale,
    required this.covers,
    required this.wholeBatchShown,
    this.cooked = false,
    this.words = const [],
    this.wholeBatch,
  });

  /// The speech for [session] in the week's [shape], on the side of the
  /// switch its cook chose ([CookSession.wholeBatch]); [denomination] is the
  /// target's stated yield for a component session, null dropping the
  /// clause. With the week's [weekStart] and [today], a meal batch is named
  /// by its ticks ([cookDayOf]): `Cooked Fri` once anybody ticked it, else
  /// its next meal.
  factory SessionSpeech.of(
    CookSession session,
    WeekShape shape, {
    YieldDenomination? denomination,
    DateTime? weekStart,
    DateTime? today,
  }) {
    // A component session is never nudged to a whole batch: batches ARE its
    // denomination (the domain returns null for it).
    final nudge = wholeBatchNudgeFor(session);
    final whole = nudge != null && session.wholeBatch;
    final component = session.isComponent;
    final ahead = session.isMadeAhead;
    final cooked = session.isMeal && wasCooked(session);
    final byTicks = weekStart == null || today == null || !session.isMeal
        ? null
        : cookDayOf(session, weekStart, today);
    final cookDay = byTicks ?? session.cookDay;
    // Never ticked, its meal of the next week becomes its cook day.
    final day = cookDay > 6
        ? 'next ${shape.labelShort(cookDay - 7)}'
        : shape.labelShort(cookDay);
    // What is cooked: the whole batch once it is chosen, else what is planned.
    final factor = whole ? nudge.factor.toDouble() : session.exactScaleFactor;
    final portions = whole ? nudge.batchPortions : session.plannedPortions;
    return SessionSpeech(
      when: ahead
          ? 'Make $day'
          : component
          // A component batch has to be ready BY its parents' cook day, not on
          // one of its own.
          ? componentWhenLabel(session.demands.map((d) => d.cookDay), shape)
          : cooked && byTicks != null
          ? 'Cooked $day'
          : 'Cook $day',
      cooked: cooked && byTicks != null,
      // A batch of one recipe goes without saying.
      scaleShown: component || ahead || (factor - 1).abs() >= 1e-9,
      scale: ahead
          ? batchCountText(factor)
          : component
          ? componentScaleLabel(session)
          : batchSize(factor, portions),
      trackScale: component || ahead
          ? formatScale(session.batchesToCook ?? 0)
          : batchTick(factor, portions),
      covers: ahead
          ? madeAheadLine(
              session,
              denomination: denomination,
              weekStart: weekStart,
            )
          : component
          ? componentCoversLine(session, shape, denomination: denomination)
          : coversLine(
              session,
              shape,
              spare: whole ? nudge.leftoverPortions : null,
            ),
      // One line per demand said in one of this recipe's own words.
      words: [
        for (final d in session.demands)
          if (componentDemandLine(
                quantity: d.quantity,
                measure: d.measure,
                batches: d.batches,
              )
              case final line?)
            line,
      ],
      wholeBatchShown: whole,
      wholeBatch: nudge == null
          ? null
          : wholeBatchChoice(nudge, plannedPortions: session.plannedPortions),
    );
  }

  /// The day this batch is named for — `Cook Mon`, or a component's `Cook by
  /// Sat`.
  final String when;

  /// The batch as the reader sees it ([batchSize]): `×2`, a part batch's
  /// `1¾ portions`, a component's `×¼ batch`, or the nudged whole batch while
  /// the toggle is on.
  final String scale;

  /// Whether [scale] is printed beside [when]: not for one whole recipe.
  final bool scaleShown;

  /// Whether [when] names the day it was cooked (`Cooked Fri`), worn with a
  /// check.
  final bool cooked;

  /// The same scale with no denomination word ([batchTick]), for the tick on
  /// a seven-day track where a day is sixty-odd pixels wide.
  final String trackScale;

  /// The "covers …" sentence.
  final String covers;

  /// One line per demand said in one of the recipe's own words: "3 blob → 45 g
  /// → 0.15 of a batch" ([componentDemandLine]). Empty for meal sessions and
  /// catalog-unit demands.
  final List<String> words;

  /// Whether the whole-batch view is the one on screen.
  final bool wholeBatchShown;

  /// The two sides of the exact-or-whole-batch switch ([wholeBatchChoice]).
  /// Null when the batch is already whole, and for every component session.
  final ({String exact, String whole})? wholeBatch;
}

/// What one day carries on a Cook row's track: nothing, a day this batch feeds,
/// or a day it feeds past its keep window (reachable only from the freezer).
enum CookTrackDot { none, eaten, pastWindow }

/// One day of one recipe's track on the wide Cook sheet.
class CookTrackDay {
  const CookTrackDay({
    this.keeps = false,
    this.cookScale,
    this.unscaled = false,
    this.dot = CookTrackDot.none,
  });

  /// The keep window runs through this day — the herb-soft band.
  final bool keeps;

  /// A cook session starts here, and this is its `×N` — the herb tick.
  final String? cookScale;

  /// A batch is wanted here and the plan could not scale it: the tick of a
  /// component gap.
  final bool unscaled;

  /// Whether a meal eats from this recipe today, and whether it is inside the
  /// window.
  final CookTrackDot dot;
}

/// The seven days of one recipe's track, merged from all of its sessions.
///
/// Each session contributes a tick on its cook day, a band to the end of its
/// keep window ([CookTimelineSpec] owns the geometry) and a dot on every other
/// day it feeds, amber past the window. Sessions of one recipe never share a
/// day.
List<CookTrackDay> cookTrackDays(List<(CookSession, String)> sessions) {
  final keeps = List.filled(7, false);
  final scales = List<String?>.filled(7, null);
  final dots = List.filled(7, CookTrackDot.none);
  final specs = timelinesOf([for (final (s, _) in sessions) s]);
  for (final (i, (session, scale)) in sessions.indexed) {
    if (session.cookDay < 0 || session.cookDay > 6) continue;
    final spec = specs[i];
    scales[session.cookDay] = scale;
    final windowEnd = spec.freshTo.floor().clamp(0, 6);
    for (var day = session.cookDay; day <= windowEnd; day++) {
      keeps[day] = true;
    }
    for (final day in session.coveredDays) {
      if (day == session.cookDay || day < 0 || day > 6) continue;
      dots[day] = day > spec.freshTo
          ? CookTrackDot.pastWindow
          : CookTrackDot.eaten;
    }
  }
  return [
    for (var day = 0; day < 7; day++)
      CookTrackDay(keeps: keeps[day], cookScale: scales[day], dot: dots[day]),
  ];
}

/// The track of a component the plan could not derive: a tick on every day a
/// batch is wanted, no band and no scale.
List<CookTrackDay> cookTrackDaysForGap(Iterable<int> days) {
  final wanted = days.where((d) => d >= 0 && d <= 6).toSet();
  return [
    for (var day = 0; day < 7; day++)
      CookTrackDay(unscaled: wanted.contains(day)),
  ];
}

/// The day-of-month figure under a day's initials on the sheet's shared axis.
String cookSheetDayNumber(DateTime weekStart, int dayOfWeek) =>
    '${weekStart.add(Duration(days: dayOfWeek)).day}';
