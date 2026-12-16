/// The ruling `formatAmount` rests on, held by the fonts themselves.
///
/// The amount rule prints vulgar glyphs (`1½`, `⅔`). The reason it once did
/// NOT was a claim about the bundled faces — that they do not carry every one
/// of them, and a tofu box is worse than a slash. That claim is false, and a
/// claim about a binary asset is exactly the kind that rots silently: a font
/// swapped for a subset build would put tofu on every recipe page and no test
/// would notice.
///
/// So this reads each bundled `.ttf`'s own `cmap` table and asserts every
/// glyph the app prints outside plain ASCII maps to a glyph id — the nine
/// fractions, and the cent sign a price under a dollar is printed with
/// (`77¢`). Pure Dart, through `test/helpers/font_tables.dart`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/font_tables.dart';

/// Every non-ASCII glyph the app prints: the nine fractions `formatAmount`
/// can print, and `formatMoney`'s cent sign.
const _glyphs = ['½', '⅓', '⅔', '¼', '¾', '⅛', '⅜', '⅝', '⅞', '¢'];

void main() {
  final fonts =
      Directory('assets/fonts')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.ttf'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('the app bundles fonts to read', () {
    expect(fonts, isNotEmpty);
  });

  for (final font in fonts) {
    test('${font.uri.pathSegments.last} maps every glyph the app prints', () {
      final mapped = FontTables(
        font.readAsBytesSync(),
      ).glyphIds({for (final g in _glyphs) g.runes.single}).keys.toSet();
      for (final glyph in _glyphs) {
        expect(
          mapped.contains(glyph.runes.single),
          isTrue,
          reason: '$glyph is missing from ${font.uri.pathSegments.last}',
        );
      }
    });
  }
}
