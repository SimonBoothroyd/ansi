/// *Ingredients*: everything the feast needs, to get out before you start.
///
/// One row an ingredient, by name, with every dish that wants it under it in
/// the dish's colour, each with its own amount: they are measured out apart,
/// so nothing is summed. A tap marks it got out, on this device and while the
/// page is open.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../domain/feast_ingredients.dart';
import '../domain/feast_timeline.dart';
import 'feast_dish_palette.dart';

class FeastIngredientsList extends StatelessWidget {
  const FeastIngredientsList({
    required this.timeline,
    required this.ingredients,
    required this.gotOut,
    required this.onTap,
    this.wide = false,
    super.key,
  });

  final FeastTimeline timeline;
  final FeastIngredients ingredients;

  /// The ids of those marked got out.
  final Set<String> gotOut;
  final void Function(String id) onTap;

  /// Two columns, in larger words.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final all = ingredients.all;
    Widget column(Iterable<FeastIngredient> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in rows)
          _Row(
            key: ValueKey('feast-ingredient-${i.id}'),
            ingredient: i,
            timeline: timeline,
            out: gotOut.contains(i.id),
            wide: wide,
            onTap: () => onTap(i.id),
          ),
      ],
    );
    if (!wide) return column(all);
    // Read down the first column, then the second.
    final half = (all.length / 2).ceil();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: column(all.take(half))),
        const SizedBox(width: 28),
        Expanded(child: column(all.skip(half))),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.ingredient,
    required this.timeline,
    required this.out,
    required this.wide,
    required this.onTap,
    super.key,
  });

  final FeastIngredient ingredient;
  final FeastTimeline timeline;
  final bool out;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = wide ? 15.5 : 14.5;
    return FTappable(
      semanticsLabel: out ? '${ingredient.name}, got out' : ingredient.name,
      onPress: onTap,
      child: Opacity(
        opacity: out ? 0.45 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AnsiColors.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  color: out ? AnsiColors.herb : AnsiColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: out ? AnsiColors.herb : AnsiColors.muted,
                    width: 1.5,
                  ),
                ),
                child: out
                    ? const Icon(
                        FLucideIcons.check,
                        size: 14,
                        color: AnsiColors.surface,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ingredient.name,
                      style: ansiSans(
                        size: wide ? 17.5 : 16,
                        weight: FontWeight.w600,
                      ),
                    ),
                    for (final use in ingredient.uses)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: FeastDishSwatch(
                                look: timeline.lookOf(use.dish),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: _use(use, size)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _use(FeastDishUse use, double size) {
    final soft = ansiSans(size: size, color: AnsiColors.muted);
    return Text.rich(
      TextSpan(
        style: soft,
        children: [
          if (use.amount.isNotEmpty)
            TextSpan(
              text: '${use.amount} ',
              style: soft.copyWith(
                color: AnsiColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          TextSpan(
            text: [
              timeline.dishTitle(use.dish),
              ?use.note,
              if (use.optional) 'optional',
            ].join(' · '),
          ),
        ],
      ),
    );
  }
}
