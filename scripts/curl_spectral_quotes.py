#!/usr/bin/env python3
"""Redraws Spectral's single quotes as a dot and a tail, in every bundled weight.

Spectral draws its apostrophe (U+2019) and its opening quote (U+2018) as a
straight tapered wedge. At heading sizes that wedge reads as a prime, so
"What’s" looks like "What′s". This replaces both outlines with the classic
book shape: the face's own round full stop as the dot, with a tail that curls
down and to the left (U+2019) or up and to the right (U+2018, the same shape
turned over). The double quotes are composites of the singles, so they follow.

Each glyph keeps its advance width, its vertical band and its horizontal
centre, so spacing and kerning are unchanged. The italics are slanted by the
face's own italic angle. Running it twice is harmless: the shape is built from
the full stop, never from the glyph it replaces.

Spectral is under the SIL Open Font License 1.1 with no Reserved Font Name,
so a modified copy may keep its name; `app/assets/fonts/README.md` records the
change. `app/test/structure/serif_quotes_are_curled_test.dart` holds it.

Run from the repo root with fontTools available, for example:

    uv run --with fonttools scripts/curl_spectral_quotes.py
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FONTS = Path(__file__).resolve().parent.parent / "app" / "assets" / "fonts"

# The tail, as cubic segments in units of the dot's radius around its centre:
# down the outer (right) edge to the tip, back up the inner edge into the dot.
_START = (0.97, 0.15)
_OUTER = ((1.02, -0.95), (0.45, -2.05), (-0.85, -2.75))
_INNER = ((-0.05, -2.05), (0.40, -1.45), (0.05, -0.80))

# The overlap flag, so a renderer fills the dot and tail as one shape.
_OVERLAP_SIMPLE = 0x40


def _signed_area(points: list[tuple[float, float]]) -> float:
    return sum(
        x0 * y1 - x1 * y0
        for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1])
    )


def _contours(recording: RecordingPen) -> list[list[tuple[str, tuple]]]:
    out, current = [], []
    for op, args in recording.value:
        current.append((op, args))
        if op in ("closePath", "endPath"):
            out.append(current)
            current = []
    return out


def _on_curve(contour) -> list[tuple[float, float]]:
    pts = []
    for op, args in contour:
        if args:
            pts.append(args[-1])
    return pts


def _apostrophe(font: TTFont) -> RecordingPen:
    """The dot and tail at the origin: dot centred on (0, 0)."""
    glyphs = font.getGlyphSet()
    period = RecordingPen()
    glyphs["period"].draw(period)
    pts = [p for c in _contours(period) for p in _on_curve(c)]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    r = (max(xs) - min(xs)) / 2

    shape = RecordingPen()
    period.replay(TransformPen(shape, (1, 0, 0, 1, -cx, -cy)))

    def at(p):
        return (p[0] * r, p[1] * r)

    tail = [at(_START), *[at(p) for p in _OUTER], *[at(p) for p in _INNER]]
    dot_clockwise = _signed_area(_on_curve(_contours(period)[0])) < 0
    tail_clockwise = _signed_area([tail[0], tail[3], tail[6]]) < 0
    shape.moveTo(tail[0])
    if dot_clockwise == tail_clockwise:
        shape.curveTo(tail[1], tail[2], tail[3])
        shape.curveTo(tail[4], tail[5], tail[6])
    else:
        # The same outline, walked the other way round.
        shape.lineTo(tail[6])
        shape.curveTo(tail[5], tail[4], tail[3])
        shape.curveTo(tail[2], tail[1], tail[0])
    shape.closePath()
    return shape


def _bounds(rec: RecordingPen) -> tuple[float, float, float, float]:
    pts = [a for _, args in rec.value for a in args]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def _place(font: TTFont, name: str, shape: RecordingPen, turn: bool) -> None:
    """Draws [shape] into glyph [name], in the old glyph's band and centre."""
    glyf = font["glyf"]
    old = glyf[name]
    old.recalcBounds(glyf)
    old_cx = (old.xMin + old.xMax) / 2
    top = old.yMax

    slant = math.tan(math.radians(-font["post"].italicAngle))
    m = (-1, 0, 0, -1, 0, 0) if turn else (1, 0, 0, 1, 0, 0)

    # Turn it, lift it into the band, then slant it about the baseline.
    turned = RecordingPen()
    shape.replay(TransformPen(turned, m))
    _, _, _, y_max = _bounds(turned)
    lifted = RecordingPen()
    turned.replay(TransformPen(lifted, (1, 0, 0, 1, 0, top - y_max)))
    slanted = RecordingPen()
    lifted.replay(TransformPen(slanted, (1, 0, slant, 1, 0, 0)))
    x_min, _, x_max, _ = _bounds(slanted)
    dx = old_cx - (x_min + x_max) / 2

    tt = TTGlyphPen(None)
    slanted.replay(TransformPen(Cu2QuPen(tt, max_err=1.0), (1, 0, 0, 1, dx, 0)))
    glyph = tt.glyph()
    glyph.flags[0] |= _OVERLAP_SIMPLE
    glyf[name] = glyph
    glyph.recalcBounds(glyf)
    width, _ = font["hmtx"][name]
    font["hmtx"][name] = (width, glyph.xMin)


def main() -> int:
    fonts = Path(sys.argv[1]) if len(sys.argv) > 1 else FONTS
    files = sorted(fonts.glob("Spectral-*.ttf"))
    if not files:
        print(f"no Spectral fonts under {fonts}", file=sys.stderr)
        return 1
    for path in files:
        font = TTFont(path)
        shape = _apostrophe(font)
        _place(font, "quoteright", shape, turn=False)
        _place(font, "quoteleft", shape, turn=True)
        font.save(path)
        print(f"curled {path.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
