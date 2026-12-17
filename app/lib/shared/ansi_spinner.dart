/// The app's one spinner: Forui's circular progress, turning on its own
/// centre.
///
/// `FCircularProgress` is a Lucide glyph under a `Transform.rotate`, and the
/// rotation pivots on the centre of the glyph's *box*. Squeeze that box (a
/// `SizedBox` smaller than the glyph) and the glyph does not shrink with it:
/// the text paints from the box's top-left and spills out down and to the
/// right, so the ring's centre sits off the pivot and it turns like a cam.
///
/// So callers pick a `size` and never a box. This widget is a square the
/// exact size of the glyph its variant resolves to, and lays the progress out
/// at that size, centred, even when a parent hands it a tighter box — the ring
/// then overflows evenly on every side instead of wobbling.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

class AnsiSpinner extends StatelessWidget {
  const AnsiSpinner({
    this.size = FCircularProgressSizeVariant.md,
    this.semanticsLabel,
    super.key,
  });

  /// The glyph's size: `xs` beside a line of small text or in a button,
  /// `md` (the default) for a spinner that stands on its own.
  final FCircularProgressSizeVariant size;

  final String? semanticsLabel;

  /// The side of the square the glyph is drawn in, as `FCircularProgress`
  /// itself resolves it.
  static double dimensionOf(
    BuildContext context,
    FCircularProgressSizeVariant size,
  ) {
    final style =
        FInheritedCircularProgressStyle.of(context) ??
        context.theme.circularProgressStyles.resolve({
          size,
          context.platformVariant,
        });
    return style.iconStyle.size ?? IconTheme.of(context).size ?? 24;
  }

  @override
  Widget build(BuildContext context) {
    final side = dimensionOf(context, size);
    return SizedBox.square(
      dimension: side,
      child: OverflowBox(
        minWidth: side,
        maxWidth: side,
        minHeight: side,
        maxHeight: side,
        child: FCircularProgress(size: size, semanticsLabel: semanticsLabel),
      ),
    );
  }
}
