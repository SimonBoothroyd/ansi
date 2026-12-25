/// The panel's cost reading, and the chip pair that flips between macros and
/// cost.
///
/// Three cells: `$2.54 / a serving`, `$10.17 / the recipe`, `Sep / prices
/// from`. A recipe that says no servings reads `$2.10 / per 100 g` in the
/// first, or has only the other two ([FigureBasis]). An `OLDEST` row names the
/// one line with an older price. An unpriced line removes the cells: the
/// refusal counts the lines and `UNPRICED` names
/// them. Where some lines are priced, the refusal adds `at least $1.65 a
/// serving · at least $6.60 the recipe` as a floor; with nothing priced it
/// stays plain.
library;

import 'package:flutter/widgets.dart';

import '../../../core/money.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/words.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/cost_words.dart';
import '../../../shared/incomplete_macros.dart';
import '../domain/figure_basis.dart';
import '../domain/recipe_cost.dart';
import 'recipe_macro_panel.dart';

/// The `Macros | Cost` chip pair with `per serving` ([basis]) beside it.
class FiguresToggle extends StatelessWidget {
  const FiguresToggle({
    required this.cost,
    required this.onChanged,
    this.basis = FigureBasis.serving,
    super.key,
  });

  /// What both readings are stated for.
  final FigureBasis basis;

  /// Whether COST is the current reading.
  final bool cost;

  /// The reading the tapped chip asks for.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        AnsiChip(
          label: 'Macros',
          selected: !cost,
          onTap: () => onChanged(false),
        ),
        const SizedBox(width: 6),
        AnsiChip(label: 'Cost', selected: cost, onTap: () => onChanged(true)),
        const SizedBox(width: 10),
        // Both readings are for the one basis, said once beside the pair.
        Text(basis.per, style: ansiLabel()),
      ],
    ),
  );
}

/// The cost strip: cells when every counted line is priced, the refusal
/// otherwise, and the named rows under either.
class RecipeCostPanel extends StatelessWidget {
  const RecipeCostPanel({
    required this.summary,
    this.header,
    this.basis = FigureBasis.serving,
    super.key,
  });

  /// What the first cell is stated for.
  final FigureBasis basis;

  /// The recipe's cost. Null while costs load; the panel then draws nothing.
  final RecipeCostSummary? summary;

  /// What stands over the strip; see [RecipeMacroPanel.header].
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final summary = this.summary;
    // See [RecipeMacroPanel]: the header outlives the reading under it.
    if (summary == null) return header ?? const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header ??
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(basis.per.toUpperCase(), style: ansiLabel()),
            ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AnsiColors.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: summary.incomplete
              ? _Refusal(summary: summary)
              : _Cells(summary: summary, basis: basis),
        ),
        _Named(summary: summary),
      ],
    );
  }
}

class _Cells extends StatelessWidget {
  const _Cells({required this.summary, required this.basis});

  final RecipeCostSummary summary;
  final FigureBasis basis;

  @override
  Widget build(BuildContext context) {
    // Non-null: cells are only built for a complete summary.
    final month = summary.newestPrice;
    return PanelCells(
      cells: [
        // The whole batch is the recipe, which the next cell says.
        if (basis != FigureBasis.batch)
          if (basis.centsOf(summary) case final cents?)
            (
              formatMoneyRounded(cents),
              basis == FigureBasis.serving ? 'a serving' : basis.per,
            ),
        (formatMoneyRounded(summary.totalCents!), 'the recipe'),
        if (month != null) (formatMonthShort(month), 'prices from'),
      ],
    );
  }
}

/// No cost and why, with the floor the priced lines reach where there is one.
class _Refusal extends StatelessWidget {
  const _Refusal({required this.summary});

  final RecipeCostSummary summary;

  @override
  Widget build(BuildContext context) {
    final floor = costFloor(summary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IncompleteBadge(),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  costRefusal(summary),
                  style: ansiMono(size: 11, color: AnsiColors.muted),
                ),
              ),
            ],
          ),
          // The count beside the badge is the whole reason: no second line
          // restates it.
          if (floor != null) ...[
            const SizedBox(height: 8),
            // A cell's weight, one size down to fit its `at least` wording.
            Text(floor, style: ansiMono(size: 13, weight: FontWeight.w500)),
          ],
        ],
      ),
    );
  }
}

/// `UNPRICED`, `OLDEST` and `OPTIONAL` rows. An imprecise line (`handful`,
/// `to taste`) is left out of the figure by rule and goes unnamed: there is
/// nothing to fix.
class _Named extends StatelessWidget {
  const _Named({required this.summary});

  final RecipeCostSummary summary;

  @override
  Widget build(BuildContext context) {
    final unpriced = unpricedNames(summary);
    final oldest = oldestPriceLine(summary);
    final optional = optionalCostNames(summary);
    if (unpriced == null && oldest == null && optional == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (unpriced != null)
            PanelNoteRow(
              label: 'UNPRICED',
              names: unpriced,
              // The one row naming something fixable, so it wears the markers'
              // amber.
              labelColor: AnsiColors.aging,
            ),
          if (oldest != null) PanelNoteRow(label: 'OLDEST', names: oldest),
          if (optional != null)
            PanelNoteRow(label: 'OPTIONAL', names: optional),
        ],
      ),
    );
  }
}
