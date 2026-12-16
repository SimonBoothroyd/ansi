/// The feast's dish colours: five hues from the Okabe–Ito set, safe for the
/// common kinds of colour blindness, then the same five striped, then
/// dotted ([feastDishLook]). Three are dark with white text and two light
/// with dark text, so lightness separates them as well as hue. Colour is
/// never the only cue: every block names its task, every timer its dish.
library;

import 'package:flutter/widgets.dart';

import '../../../core/theme/ansi_tokens.dart';
import '../domain/feast_timeline.dart';

/// One hue's family: the solid a hands-on job is filled with, the tint a
/// timer's bar is washed with, the ink its outline and words take, the text
/// set on the solid, and the pattern's ink over the solid.
@immutable
class FeastHue {
  const FeastHue({
    required this.solid,
    required this.tint,
    required this.ink,
    required this.onSolid,
    required this.patternOnSolid,
  });

  final Color solid;
  final Color tint;
  final Color ink;
  final Color onSolid;
  final Color patternOnSolid;

  /// The pattern's ink over [tint]: the hue's own ink, faint.
  Color get patternOnTint => ink.withValues(alpha: 0.22);
}

const _onDark = Color(0x80FFFFFF);
const _onLight = Color(0x5918211C);

/// The five hues, in dish order: blue, vermilion, mint, yellow, charcoal.
const kFeastHues = <FeastHue>[
  FeastHue(
    solid: Color(0xFF0072B2),
    tint: Color(0xFFD6E8F4),
    ink: Color(0xFF0072B2),
    onSolid: AnsiColors.surface,
    patternOnSolid: _onDark,
  ),
  FeastHue(
    solid: Color(0xFFC25400),
    tint: Color(0xFFF6DDCB),
    ink: Color(0xFFC25400),
    onSolid: AnsiColors.surface,
    patternOnSolid: _onDark,
  ),
  FeastHue(
    solid: Color(0xFF7FD1B9),
    tint: Color(0xFFE2F4EE),
    ink: Color(0xFF1F7A62),
    onSolid: AnsiColors.ink,
    patternOnSolid: _onLight,
  ),
  FeastHue(
    solid: Color(0xFFF0E442),
    tint: Color(0xFFFBF7D0),
    ink: Color(0xFF6E6400),
    onSolid: AnsiColors.ink,
    patternOnSolid: _onLight,
  ),
  FeastHue(
    solid: Color(0xFF3A3A3A),
    tint: Color(0xFFE4E4E2),
    ink: Color(0xFF3A3A3A),
    onSolid: AnsiColors.surface,
    patternOnSolid: _onDark,
  ),
];

FeastHue feastHueOf(FeastDishLook look) => kFeastHues[look.hue];

/// Draws a dish's pattern ([FeastDishPattern.striped] or
/// [FeastDishPattern.dotted]) in [color] over the box it is given; a solid
/// dish draws nothing.
class FeastPatternPainter extends CustomPainter {
  const FeastPatternPainter(this.pattern, this.color);

  final FeastDishPattern pattern;
  final Color color;

  /// One stripe or dot every this many pixels.
  static const step = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (pattern == FeastDishPattern.solid) return;
    final paint = Paint()..color = color;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    if (pattern == FeastDishPattern.striped) {
      paint
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      // Down-right diagonals, 135° as the board draws them.
      for (var x = -size.height; x < size.width; x += step) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x + size.height, size.height),
          paint,
        );
      }
    } else {
      for (var y = step / 2; y < size.height; y += step) {
        for (var x = step / 2; x < size.width; x += step) {
          canvas.drawCircle(Offset(x, y), 1.2, paint);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FeastPatternPainter old) =>
      old.pattern != pattern || old.color != color;
}

/// A dish's dot, in its hue with the hue's ink round it: the Timers list's
/// and the phone foot's marker.
class FeastDishDot extends StatelessWidget {
  const FeastDishDot({required this.look, this.size = 10, super.key});

  final FeastDishLook look;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hue = feastHueOf(look);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: hue.solid,
        shape: BoxShape.circle,
        border: Border.all(color: hue.ink),
      ),
    );
  }
}
