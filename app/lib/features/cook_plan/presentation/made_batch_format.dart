/// The words a batch made ahead is said in, on the Week, on Cook and on the
/// sheet that makes one. Pure Dart.
library;

import '../../../core/units/portions.dart';
import '../../../core/words.dart';
import '../../recipes/domain/component_math.dart';
import '../../recipes/presentation/component_format.dart';
import '../domain/cook_plan.dart';
import '../domain/made_batch.dart';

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

/// `Garam Masala, 2 tsp, from the jar you made on 6 Sep. Nothing to cook or
/// buy.` Past its date, it says that instead: it is there, and the cook
/// decides.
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
  final end = use.pastDate ? 'It’s past its date.' : 'Nothing to cook or buy.';
  return '$what, from the jar you made on ${formatDayMonth(use.madeOn)}. $end';
}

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
