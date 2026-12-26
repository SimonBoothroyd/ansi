/// A day's batches made ahead, on the Week: under its meals, as nobody eats
/// them.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/week_shape.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/guarded_navigation.dart';
import '../../account/data/household_providers.dart';
import '../../cook_plan/domain/made_batch.dart';
import '../../cook_plan/presentation/made_batch_format.dart';
import '../../cook_plan/presentation/made_batch_view_models.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import 'make_batch_sheet.dart';

/// `AHEAD  Garam Masala  1 batch  −`, a row each. Nothing on a day that makes
/// none.
class MadeBatchRows extends ConsumerWidget {
  const MadeBatchRows({
    required this.weekStart,
    required this.dayOfWeek,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 12, 4),
    super.key,
  });

  final DateTime weekStart;
  final int dayOfWeek;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batches = ref.watch(
      madeBatchesOnProvider(dayDate(weekStart, dayOfWeek)),
    );
    if (batches.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: padding,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: SizedBox(
              width: 62,
              child: Text(
                'AHEAD',
                style: ansiMono(
                  size: 10,
                  color: AnsiColors.muted,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                for (final batch in batches)
                  _BatchRow(
                    batch: batch,
                    weekStart: weekStart,
                    dayOfWeek: dayOfWeek,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The date of [dayOfWeek] in the week beginning [weekStart].
DateTime dayDate(DateTime weekStart, int dayOfWeek) =>
    DateTime(weekStart.year, weekStart.month, weekStart.day + dayOfWeek);

class _BatchRow extends ConsumerWidget {
  const _BatchRow({
    required this.batch,
    required this.weekStart,
    required this.dayOfWeek,
  });

  final MadeBatch batch;
  final DateTime weekStart;
  final int dayOfWeek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(weekShapeProvider).labelFull(dayOfWeek);
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.pushOnce(
              // At what is being made, with the week's own optional lines.
              recipePageRoute(
                batch.recipeId,
                weekKey: isoDateOf(weekStart),
                batches: batch.batches,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                batch.title,
                style: ansiSans(
                  size: 15,
                  color: AnsiColors.herbDeep,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        AnsiTap(
          onTap: () => unawaited(
            showMadeBatchSheet(
              context,
              weekStart: weekStart,
              dayOfWeek: dayOfWeek,
              batch: batch,
            ),
          ),
          semanticsLabel: 'Change the batch, ${batchCountText(batch.batches)}',
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Text(
            batchCountText(batch.batches),
            style: ansiMono(size: 11, color: AnsiColors.herbDeep),
          ),
        ),
        AnsiTap(
          onTap: () =>
              unawaited(removeMadeBatch(context, ref, batch, day: day)),
          semanticsLabel: 'Remove the batch',
          color: AnsiColors.muted,
          padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
          child: const Icon(FLucideIcons.minus, size: 16),
        ),
      ],
    );
  }
}
