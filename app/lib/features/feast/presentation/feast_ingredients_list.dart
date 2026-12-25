/// *Ingredients*: everything the feast needs, to get out before you start.
///
/// It reads as Shop does: one row an ingredient, by name, a box to check, the
/// amount in mono down the right, and under the name the dishes that want it.
/// An ingredient in one dish has its amount on its own line; one in several
/// has each dish's beside that dish, since they are measured out apart and
/// nothing is summed. A note reads as it does on the recipe's page. A tap
/// marks a row got out, on this device and while the page is open.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_check_box.dart';
import '../../recipes/presentation/ingredient_line.dart'
    show noteSpans, optionalSpans;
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
    Widget card(List<FeastIngredient> rows) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AnsiColors.surface,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(AnsiRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (n, i) in rows.indexed) ...[
            if (n > 0) Container(height: 1, color: AnsiColors.line),
            _Row(
              key: ValueKey('feast-ingredient-${i.id}'),
              ingredient: i,
              timeline: timeline,
              out: gotOut.contains(i.id),
              wide: wide,
              onTap: () => onTap(i.id),
            ),
          ],
        ],
      ),
    );
    // Read down the first column, then the second.
    final half = (all.length / 2).ceil();
    final out = all.where((i) => gotOut.contains(i.id)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          child: Text(
            out == 0
                ? 'TO GET OUT · ${all.length}'
                : 'TO GET OUT · $out OF ${all.length}',
            key: const ValueKey('feast-ingredients-count'),
            style: ansiLabel(),
          ),
        ),
        if (!wide || all.length < 2)
          card(all)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: card(all.sublist(0, half))),
              const SizedBox(width: 14),
              Expanded(child: card(all.sublist(half))),
            ],
          ),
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
    final uses = ingredient.uses;
    final only = uses.length == 1 ? uses.single : null;
    final ink = out ? AnsiColors.muted : AnsiColors.ink;
    final strike = out ? TextDecoration.lineThrough : null;
    Widget amount(FeastDishUse use) => Text(
      use.amount,
      textAlign: TextAlign.right,
      style: ansiMono(
        size: wide ? 15 : 14,
        weight: FontWeight.w500,
        color: ink,
      ),
    );
    return FTappable(
      semanticsLabel: out ? '${ingredient.name}, got out' : ingredient.name,
      onPress: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AnsiCheckBox(checked: out),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _line(
                    Text(
                      ingredient.name,
                      style: ansiSans(
                        size: 16,
                        weight: FontWeight.w500,
                        color: ink,
                      ).copyWith(decoration: strike),
                    ),
                    only == null ? null : amount(only),
                  ),
                  for (final use in uses)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: _line(
                        _dish(use),
                        only == null ? amount(use) : null,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// [left], and [right] against the row's edge. A long amount wraps rather
  /// than squeezing the words out.
  Widget _line(Widget left, Widget? right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      if (right != null) ...[
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 130),
          child: right,
        ),
      ],
    ],
  );

  Widget _dish(FeastDishUse use) {
    final size = wide ? 14.0 : 13.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: FeastDishSwatch(look: timeline.lookOf(use.dish)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: ansiSans(size: size, color: AnsiColors.muted),
              children: [
                TextSpan(text: timeline.dishTitle(use.dish)),
                ...noteSpans(use.note, size: size),
                ...optionalSpans(optional: use.optional),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
