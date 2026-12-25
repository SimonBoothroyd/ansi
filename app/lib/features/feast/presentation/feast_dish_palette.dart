/// The feast's dish colours: five hues from the Okabe–Ito set, safe for the
/// common kinds of colour blindness, then the same five striped, then
/// dotted ([feastDishLook]). Three are dark with white text and two light
/// with dark text, so lightness separates them as well as hue. Colour is
/// never the only cue: every block names its task, every timer its dish,
/// and the dish key ([FeastDishKey]) names each colour.
///
/// Every word drawn on a dish's colour reads at 4.5 to 1 or better (WCAG
/// AA for small text): on a solid it is [FeastHue.onSolid], set on a plate
/// of the solid where a pattern would run under it; on a tint it is
/// [FeastHue.onTint], dark enough to hold over the running fill and the
/// pattern too.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_tap.dart';
import '../domain/feast_timeline.dart';

/// One hue's family: the solid a hands-on job is filled with, the tint a
/// timer's bar is washed with, the ink its outline takes, the words set on
/// the solid and on the tint, and the pattern's ink over the solid.
@immutable
class FeastHue {
  const FeastHue({
    required this.solid,
    required this.tint,
    required this.ink,
    required this.onSolid,
    required this.onTint,
    required this.patternOnSolid,
  });

  final Color solid;
  final Color tint;

  /// A bar's outline and dashes, and the pattern over a tint.
  final Color ink;

  /// Words on [solid]: a hands-on job's name and start.
  final Color onSolid;

  /// Words on [tint], the page and the running fill: a bar's name and end,
  /// a rail's letter.
  final Color onTint;
  final Color patternOnSolid;

  /// The pattern's ink over [tint]: the hue's own ink, faint.
  Color get patternOnTint => ink.withValues(alpha: 0.22);

  /// How much of [solid] fills a running bar up to now.
  static const runningAlpha = 0.26;

  /// The part of a running bar that has run: [solid] over [tint].
  Color get running =>
      Color.alphaBlend(solid.withValues(alpha: runningAlpha), tint);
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
    onTint: Color(0xFF004369),
    patternOnSolid: _onDark,
  ),
  FeastHue(
    solid: Color(0xFFC25400),
    tint: Color(0xFFF6DDCB),
    ink: Color(0xFFC25400),
    onSolid: AnsiColors.surface,
    onTint: Color(0xFF6D2F00),
    patternOnSolid: _onDark,
  ),
  FeastHue(
    solid: Color(0xFF7FD1B9),
    tint: Color(0xFFE2F4EE),
    ink: Color(0xFF1F7A62),
    onSolid: AnsiColors.ink,
    onTint: Color(0xFF175C4A),
    patternOnSolid: _onLight,
  ),
  FeastHue(
    solid: Color(0xFFF0E442),
    tint: Color(0xFFFBF7D0),
    ink: Color(0xFF6E6400),
    onSolid: AnsiColors.ink,
    onTint: Color(0xFF605700),
    patternOnSolid: _onLight,
  ),
  FeastHue(
    solid: Color(0xFF3A3A3A),
    tint: Color(0xFFE4E4E2),
    ink: Color(0xFF3A3A3A),
    onSolid: AnsiColors.surface,
    onTint: Color(0xFF313131),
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

/// A dish's colour as its blocks wear it: the solid, under its pattern.
class FeastDishSwatch extends StatelessWidget {
  const FeastDishSwatch({required this.look, super.key});

  final FeastDishLook look;

  @override
  Widget build(BuildContext context) {
    final hue = feastHueOf(look);
    return SizedBox(
      width: 22,
      height: 14,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: hue.solid,
          borderRadius: BorderRadius.circular(4),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: CustomPaint(
            painter: FeastPatternPainter(look.pattern, hue.patternOnSolid),
          ),
        ),
      ),
    );
  }
}

/// Which colour is which dish: each dish's swatch, the letter its thin bar
/// carries on a phone, and its name, in the feast's order.
class FeastDishKey extends StatelessWidget {
  const FeastDishKey({required this.timeline, this.onOpen, super.key});

  final FeastTimeline timeline;

  /// What a tap on a dish does (its recipe), or null for a dish with nothing
  /// to open. Left out, the key only names the colours.
  final VoidCallback? Function(String dish)? onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'DISHES',
        style: ansiMono(size: 10, color: AnsiColors.muted, letterSpacing: 1.4),
      ),
      const SizedBox(height: 4),
      for (final dish in timeline.setup.dishes)
        _KeyRow(
          key: ValueKey('feast-key-${dish.id}'),
          onTap: onOpen?.call(dish.id),
          child: Row(
            children: [
              FeastDishSwatch(look: timeline.lookOf(dish.id)),
              const SizedBox(width: 9),
              SizedBox(
                width: 18,
                child: Text(
                  timeline.letterOf(dish.id),
                  style: ansiMono(
                    size: 10.5,
                    weight: FontWeight.w600,
                    color: feastHueOf(timeline.lookOf(dish.id)).onTint,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  timeline.dishTitle(dish.id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ansiSans(size: 12.5),
                ),
              ),
              if (onOpen?.call(dish.id) != null)
                const Icon(
                  FLucideIcons.chevronRight,
                  size: 14,
                  color: AnsiColors.muted,
                ),
            ],
          ),
        ),
    ],
  );
}

class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.child, this.onTap, super.key});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    return tap == null
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: child,
          )
        : AnsiTap(
            onTap: tap,
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: child,
          );
  }
}
