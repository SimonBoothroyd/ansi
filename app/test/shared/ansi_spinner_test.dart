/// The spinner turns on its own centre (`lib/shared/ansi_spinner.dart`).
///
/// `FCircularProgress` rotates a glyph about the centre of the glyph's box.
/// The fault this guards is a box tighter than the glyph: the box shrinks,
/// the ink does not, and the ring's centre drifts off the pivot, so it wobbles
/// as it turns. The check is geometric — the rotating box is square and the
/// glyph's ink is centred on it — in every parent a call site has used: loose,
/// in a row beside text, and squeezed into a box smaller than itself.
library;

import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/shared/ansi_spinner.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: FTheme(
      data: ansiThemeData(),
      child: Center(child: child),
    ),
  ),
);

/// The rotating box and the glyph's ink, in global coordinates.
({Rect pivotBox, Rect ink}) _geometry(WidgetTester tester) {
  final progress = find.byType(FCircularProgress);
  expect(progress, findsOneWidget);
  final transform = tester.renderObject<RenderTransform>(
    find.descendant(of: progress, matching: find.byType(Transform)).first,
  );
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: progress, matching: find.byType(RichText)),
  );
  // Read on the first frame, before the turn has moved: the ink's corner and
  // size then describe its rect, and ink centred at rest is centred at every
  // angle.
  final pivotBox = transform.localToGlobal(Offset.zero) & transform.size;
  final inkOrigin = paragraph.localToGlobal(Offset.zero);
  return (pivotBox: pivotBox, ink: inkOrigin & paragraph.textSize);
}

void _expectCentred(WidgetTester tester) {
  final (:pivotBox, :ink) = _geometry(tester);
  expect(
    pivotBox.width,
    pivotBox.height,
    reason: 'the rotating box is not square',
  );
  expect(
    (ink.center - pivotBox.center).distance,
    lessThan(0.01),
    reason:
        'the glyph ($ink) is off the pivot ($pivotBox): it wobbles as it '
        'turns',
  );
}

void main() {
  for (final size in [
    FCircularProgressSizeVariant.xs,
    FCircularProgressSizeVariant.sm,
    FCircularProgressSizeVariant.md,
  ]) {
    testWidgets('a $size spinner turns on its own centre: loose', (
      tester,
    ) async {
      await _pump(tester, AnsiSpinner(size: size));
      _expectCentred(tester);
    });

    testWidgets('a $size spinner turns on its own centre: beside text', (
      tester,
    ) async {
      await _pump(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnsiSpinner(size: size),
            const SizedBox(width: 12),
            const Text('0:42'),
          ],
        ),
      );
      _expectCentred(tester);
    });

    testWidgets('a $size spinner turns on its own centre: squeezed', (
      tester,
    ) async {
      await _pump(
        tester,
        SizedBox(width: 10, height: 10, child: AnsiSpinner(size: size)),
      );
      _expectCentred(tester);
    });
  }

  testWidgets('the check sees the fault: a bare progress in a smaller box '
      'is off its pivot', (tester) async {
    await _pump(
      tester,
      const SizedBox(width: 14, height: 14, child: FCircularProgress()),
    );
    final (:pivotBox, :ink) = _geometry(tester);
    expect((ink.center - pivotBox.center).distance, greaterThan(1));
  });

  testWidgets('the spinner is the size of its glyph', (tester) async {
    await _pump(
      tester,
      const AnsiSpinner(size: FCircularProgressSizeVariant.xs),
    );
    final glyph = tester.widget<IconTheme>(
      find
          .descendant(
            of: find.byType(FCircularProgress),
            matching: find.byType(IconTheme),
          )
          .first,
    );
    expect(
      tester.getSize(find.byType(AnsiSpinner)),
      Size.square(glyph.data.size!),
    );
  });
}
