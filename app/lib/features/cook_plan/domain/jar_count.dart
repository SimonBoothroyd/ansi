/// How much is left in each jar made ahead, counted down the way leftovers
/// are. Pure Dart.
///
/// What is in a jar today is what was made, plus the corrections said, less
/// what the dishes cooked took (`countJars`). A dish is cooked when somebody
/// ticked a meal of it (`cookDayOf`): one still to come is only planned from
/// the jar, and one whose days went by unticked never took anything. The
/// count is an estimate, since a spoonful used outside the plan is never
/// seen, so it warns and never says a jar is gone.
library;

import 'package:meta/meta.dart';

import 'cook_plan.dart';
import 'leftovers.dart' show cookDayOf, dateOfDay;
import 'made_batch.dart';

/// One correction to a jar: `batches` more (or, negative, fewer) than the
/// count said on `day`.
typedef JarChange = ({String batchId, DateTime day, double batches});

/// A dish still to come that takes from a jar.
@immutable
class JarMeal {
  const JarMeal({
    required this.day,
    required this.title,
    this.batches,
    this.short = 0,
  });

  /// The day it is cooked.
  final DateTime day;
  final String title;

  /// All it needs, in batches of the jar's recipe, whichever jars give it;
  /// null when its amount cannot be worked out.
  final double? batches;

  /// What none of the jars on hand can give it.
  final double short;

  @override
  String toString() => 'JarMeal($day, $title, $batches, short $short)';
}

/// One jar and what is left in it.
@immutable
class JarCount {
  const JarCount({
    required this.jar,
    required this.box,
    this.uncounted = 0,
    this.coming = const [],
  });

  final MadeBatch jar;

  /// What the sums leave today, in batches. Below nothing when more was taken
  /// than there was, so a correction and a later untick both land right.
  final double box;

  /// The batches left today, never below none.
  double get left => box > _eps ? box : 0;

  /// The dishes cooked from it whose amount could not be worked out: [box]
  /// leaves them out.
  final int uncounted;

  /// The dishes still to come that take from it, soonest first.
  final List<JarMeal> coming;

  @override
  String toString() =>
      'JarCount(${jar.title}, box $box, uncounted $uncounted, $coming)';
}

/// Less than this of a batch is rounding, not food.
const _eps = 1e-6;

/// The day counting has to start for every jar still there to come out right,
/// or null when none is: the day the oldest was made, or that of a jar since
/// used up that was on hand beside it, whose dishes would otherwise be taken
/// from the wrong one.
DateTime? countFrom(Iterable<MadeBatch> jars) {
  DateTime? from;
  for (final jar in jars) {
    if (jar.goneOn != null) continue;
    var start = jar.madeOn;
    for (var moved = true; moved;) {
      moved = false;
      for (final other in jars) {
        final gone = other.goneOn;
        if (other.recipeId == jar.recipeId &&
            other.madeOn.isBefore(start) &&
            gone != null &&
            gone.isAfter(start)) {
          start = other.madeOn;
          moved = true;
        }
      }
    }
    if (from == null || start.isBefore(from)) from = start;
  }
  return from;
}

/// One line of one session taking from a jar.
class _Take {
  _Take(this.use, this.session, this.day, {required this.toCome});

  final JarUse use;
  final CookSession session;

  /// The day it is planned on, which says what is on hand.
  final DateTime day;
  final bool toCome;

  bool get cooked => session.isMeal && !toCome;
}

/// Counts every jar of [jars] down through [weeks], each a week's plan built
/// with those jars, and says what is left on [today].
///
/// Every dish takes from the oldest jar in date first and from the next for
/// what is missing. What is missing after them all is `short`, for a dish
/// still to come; for one already cooked the count was wrong, and the jar
/// reads as empty.
///
/// `plans` are [weeks] again, each [JarUse] naming the jars it takes from,
/// what there was and what is short.
({Map<String, JarCount> counts, List<CookPlan> plans}) countJars({
  required List<({DateTime weekStart, CookPlan plan})> weeks,
  required List<MadeBatch> jars,
  required List<JarChange> changes,
  required DateTime today,
}) {
  final now = DateTime(today.year, today.month, today.day);
  final box = {for (final jar in jars) jar.id: jar.batches};
  final uncounted = <String, int>{};
  final coming = <String, List<JarMeal>>{};
  final read = Map<JarUse, JarUse>.identity();

  final took = <_Take>[];
  final toCome = <_Take>[];
  for (final (:weekStart, :plan) in weeks) {
    for (final recipe in plan.recipes) {
      for (final session in recipe.sessions) {
        if (session.fromJars.isEmpty) continue;
        final planned = dateOfDay(weekStart, session.cookDay);
        final bool ahead;
        if (session.isMeal) {
          // Never cooked: every day of it went by and nobody ticked one.
          if (cookDayOf(session, weekStart, now) == null) continue;
          ahead = !session.covers.any((m) => m.eatenPortions > 1e-9);
        } else {
          // A batch made ahead counts as made from its day on.
          ahead = planned.isAfter(now);
        }
        for (final use in session.fromJars) {
          (ahead ? toCome : took).add(
            _Take(use, session, planned, toCome: ahead),
          );
        }
      }
    }
  }
  // The same order on every phone.
  int order(_Take a, _Take b) {
    final day = a.day.compareTo(b.day);
    if (day != 0) return day;
    final title = a.session.recipeTitle.compareTo(b.session.recipeTitle);
    if (title != 0) return title;
    final recipe = a.session.recipeId.compareTo(b.session.recipeId);
    return recipe != 0 ? recipe : a.use.lineId.compareTo(b.use.lineId);
  }

  void take(_Take t) {
    final from = jarsFor(jars, t.use.recipeId, t.day, cooked: t.cooked);
    if (from.isEmpty) return;
    final need = t.use.batches;
    if (need == null) {
      final jar = from.first;
      if (t.toCome) {
        (coming[jar.id] ??= []).add(
          JarMeal(day: t.day, title: t.session.recipeTitle),
        );
      } else {
        uncounted.update(jar.id, (n) => n + 1, ifAbsent: () => 1);
      }
      return;
    }
    final there = from.fold<double>(
      0,
      (sum, jar) => box[jar.id]! > _eps ? sum + box[jar.id]! : sum,
    );
    var missing = need;
    final used = <MadeBatch>[];
    for (final jar in from) {
      final has = box[jar.id]!;
      if (missing <= _eps || has <= _eps) continue;
      final given = has < missing ? has : missing;
      box[jar.id] = has - given;
      missing -= given;
      used.add(jar);
    }
    if (missing <= _eps) missing = 0;
    if (used.isEmpty) used.add(from.first);
    // Taken all the same: the last jar goes below nothing.
    box[used.last.id] = box[used.last.id]! - missing;
    if (t.toCome) {
      for (final jar in used) {
        (coming[jar.id] ??= []).add(
          JarMeal(
            day: t.day,
            title: t.session.recipeTitle,
            batches: need,
            short: jar == used.last ? missing : 0,
          ),
        );
      }
    }
    read[t.use] = t.use.copyWith(
      madeOn: used.first.madeOn,
      pastDate: used.first.pastDateOn(t.day),
      alsoMadeOn: [for (final jar in used.skip(1)) jar.madeOn],
      left: t.toCome ? there : null,
      short: t.toCome ? missing : 0,
    );
  }

  // A correction is measured after the dishes of its day, and a dish it
  // already counted stays counted.
  final said = [...changes]..sort((a, b) => a.day.compareTo(b.day));
  took.sort(order);
  var next = 0;
  void sayUntil(DateTime? day) {
    while (next < said.length) {
      if (day != null && !said[next].day.isBefore(day)) return;
      final change = said[next++];
      if (box[change.batchId] case final has?) {
        box[change.batchId] = has + change.batches;
      }
    }
  }

  for (final t in took) {
    sayUntil(t.day);
    take(t);
  }
  sayUntil(null);
  final left = {...box};
  toCome
    ..sort(order)
    ..forEach(take);

  return (
    counts: {
      for (final jar in jars)
        jar.id: JarCount(
          jar: jar,
          box: left[jar.id]!,
          uncounted: uncounted[jar.id] ?? 0,
          coming: coming[jar.id] ?? const [],
        ),
    },
    plans: [
      for (final (weekStart: _, :plan) in weeks)
        if (read.isEmpty)
          plan
        else
          plan.copyWith(
            recipes: [
              for (final recipe in plan.recipes)
                recipe.copyWith(
                  sessions: [
                    for (final s in recipe.sessions)
                      if (s.fromJars.isEmpty)
                        s
                      else
                        s.copyWith(
                          fromJars: [
                            for (final use in s.fromJars) read[use] ?? use,
                          ],
                        ),
                  ],
                ),
            ],
          ),
    ],
  );
}
