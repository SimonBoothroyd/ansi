/// The drag idiom the reorderable lists share: the grip that starts a
/// reorder, and the paper a row is lifted onto while it drags.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../core/theme/ansi_tokens.dart';

/// The explicit drag handle a reorderable row wears; nothing else starts a
/// drag, so a scroll cannot become a move. [index] is the row's position in
/// the flat list it drags within.
class DragGrip extends StatelessWidget {
  const DragGrip({required this.index, this.large = false, super.key});

  final int index;

  /// Bigger and darker, with room round it for a busy hand: the row's one
  /// control, at its right.
  final bool large;

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
    index: index,
    child: Semantics(
      label: 'Reorder',
      child: Padding(
        padding: large
            ? const EdgeInsets.fromLTRB(14, 4, 4, 18)
            : const EdgeInsets.only(right: 6, top: 2),
        child: Icon(
          FLucideIcons.gripVertical,
          size: large ? 22 : 15,
          color: large ? AnsiColors.muted : AnsiColors.line,
        ),
      ),
    ),
  );
}

/// The row under the finger while it drags, lifted onto paper.
Widget liftedRow(Widget child, int index, Animation<double> animation) =>
    DecoratedBox(
      decoration: BoxDecoration(
        color: AnsiColors.paper,
        border: Border.all(color: AnsiColors.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: child,
    );
