/// The words a batch made ahead is said in, on the Week, on Cook and on the
/// sheet that makes one. Pure Dart.
library;

import '../../../core/units/number_format.dart';
import '../../../core/units/portions.dart';
import '../../../core/units/units.dart';
import '../../../core/week_shape.dart';
import '../../../core/words.dart';
import '../../recipes/domain/component_math.dart';
import '../../recipes/presentation/component_format.dart';
import '../domain/cook_plan.dart';
import '../domain/jar_count.dart';
import '../domain/made_batch.dart';
import 'leftover_format.dart' show leftoverDay;

/// `1 batch`, `½ batch`, `2 batches`.
String batchCountText(double batches) =>
    '${formatFraction(batches)} '
    '${plural(batches > 1 ? 2 : 1, 'batch', plural: 'batches')}';

/// `makes 80 g`, scaled to [batches]; null for a recipe that states no yield.
String? batchMakesText(double batches, List<YieldDenomination> yields) {
  final first = yields.firstOrNull;
  return first == null
      ? null
      : yieldText((qty: first.qty * batches, unit: first.unit));
}

/// `made 6 Sep · till 5 Mar`, and past it `made 6 Sep · past its date, 5
/// Mar`. A recipe that does not say how long it keeps gives no date.
String onHandWords(MadeBatch batch, DateTime today) => [
  'made ${formatDayMonth(batch.madeOn)}',
  if (batch.goodTill case final till?)
    if (batch.pastDateOn(today))
      'past its date, ${formatDayMonth(till)}'
    else
      'till ${formatDayMonth(till)}',
].join(' · ');

/// [amount] of [unit] as an estimate says it: a scale's whole grams, and a
/// spoon or cup to the nearest quarter where it is no plain fraction.
String aboutNumber(double amount, Unit unit) {
  if (unit.isMetric) {
    return formatNumber(
      amount >= 10 ? amount.roundToDouble() : (amount * 10).round() / 10,
    );
  }
  final said = formatAmount(amount);
  final quarters = (amount * 4).round() / 4;
  return said.contains('.') && quarters > 0 ? formatAmount(quarters) : said;
}

/// The number [batches] of [jar]'s recipe come to, in the first way it says
/// what it makes, else in batches.
String jarAmountNumber(MadeBatch jar, double batches) {
  final first = jar.yields.firstOrNull;
  return first == null
      ? formatFraction((batches * 100).round() / 100)
      : aboutNumber(batches * first.qty, first.unit);
}

/// `72 g`, or `½ batch` of a recipe that does not say what it makes.
String jarAmount(MadeBatch jar, double batches) {
  final first = jar.yields.firstOrNull;
  return first == null
      ? batchCountText((batches * 100).round() / 100)
      : '${jarAmountNumber(jar, batches)} ${first.unit.label}';
}

/// `about 72 g left`, `none left`: an estimate, since what was used outside
/// the plan is never seen.
String jarLeftWords(JarCount count) => count.left <= 0
    ? 'none left'
    : 'about ${jarAmount(count.jar, count.left)} left';

/// `for Tue + next Fri`: the days still to come that it has enough for. Null
/// when there are none.
String? jarForWords(JarCount count, DateTime today, WeekShape shape) {
  final days = {
    for (final m in count.coming)
      if (m.short <= 0) m.day,
  };
  return days.isEmpty
      ? null
      : 'for ${days.map((d) => leftoverDay(d, today, shape)).join(' + ')}';
}

/// `Fri needs 400 g`: each day still to come that wants more than there is.
/// Null when there are none.
String? jarShortWords(JarCount count, DateTime today, WeekShape shape) {
  final short = [
    for (final m in count.coming)
      if (m.short > 0)
        [
          leftoverDay(m.day, today, shape),
          'needs',
          jarAmount(count.jar, m.batches!),
        ].join(' '),
  ];
  return short.isEmpty ? null : short.join(' · ');
}

/// `1 dish not counted`: those cooked from it whose amount could not be worked
/// out. Null when there are none.
String? jarUncountedWords(JarCount count) => count.uncounted == 0
    ? null
    : '${count.uncounted} ${plural(count.uncounted, 'dish', plural: 'dishes')} '
          'not counted';

/// [batches] of [use]'s recipe in the words its line is said in: `200 g`.
String? _inTheLine(JarUse use, double batches) {
  final (said, all) = (use.quantity, use.batches);
  if (said == null || all == null || all <= 0) return null;
  final amount = batches / all * said;
  if (use.measure case final measure?) {
    return measuredAmountText((amount * 4).round() / 4, measure.label);
  }
  final unit = use.unit;
  return unit == null ? null : '${aboutNumber(amount, unit)} ${unit.label}';
}

/// `Garam Masala, 2 tsp, from the jar you made on 6 Sep. Nothing to cook or
/// buy.` Past its date, or with too little left, it says that instead: the
/// cook decides.
String fromJarLine(JarUse use) {
  final amount = use.quantity == null
      ? null
      : componentAmountText(
          use.quantity,
          use.unit,
          measureLabel: use.measure?.label,
        );
  final what = [
    if (use.via case final via?) '${use.title} in $via' else use.title,
    ?amount,
  ].join(', ');
  final days = [use.madeOn, ...use.alsoMadeOn].map(formatDayMonth).toList();
  final jars = days.length == 1
      ? 'the jar you made on ${days.single}'
      : 'the jars you made on '
            '${days.sublist(0, days.length - 1).join(', ')} and ${days.last}';
  final left = use.left ?? 0;
  final end = [
    if (use.short > 0 && left <= 0)
      'There’s none left.'
    else if (use.short > 0)
      'Only about ${_inTheLine(use, left) ?? 'part of that'} left.',
    if (use.pastDate) 'It’s past its date.',
  ];
  return '$what, from $jars. '
      '${end.isEmpty ? 'Nothing to cook or buy.' : end.join(' ')}';
}

/// `about 200 g short of Mincemeat`: the shop's note on a dish that finds too
/// little in its jar.
String shortJarWords(JarUse use) => switch (_inTheLine(use, use.short)) {
  final short? => 'about $short short of ${use.title}',
  null => 'short of ${use.title}',
};

/// Under a made-ahead session: `made ahead, nobody eating it · makes 80 g ·
/// till 5 Mar`.
String madeAheadLine(
  CookSession session, {
  YieldDenomination? denomination,
  DateTime? weekStart,
}) => [
  'made ahead, nobody eating it',
  ?batchMakesText(session.scaleFactor, [?denomination]),
  if (weekStart != null)
    if (goodTillOf(
          DateTime(
            weekStart.year,
            weekStart.month,
            weekStart.day + session.cookDay,
          ),
          session.keepsForDays,
        )
        case final till?)
      'till ${formatDayMonth(till)}',
].join(' · ');
