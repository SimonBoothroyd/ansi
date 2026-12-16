/// Structural test: the serif's apostrophe reads as an apostrophe.
///
/// Spectral, as published, draws `’` and `‘` as a straight tapered wedge. At
/// heading sizes that wedge reads as a prime, so *What’s in your kitchen?*
/// looked like *What′s*, though the string already carried the typographic
/// apostrophe. The fix is in the face, not the strings:
/// `scripts/curl_spectral_quotes.py` redraws both glyphs in every bundled
/// Spectral weight as the face's own round full stop with a curled tail, and
/// the double quotes, which are composites of the singles, follow.
///
/// A font swapped for a fresh download would bring the wedge back with no
/// test noticing, so this reads each bundled Spectral file and asserts both
/// glyphs are drawn as the dot and its tail: two contours, where the wedge is
/// one. Pure Dart, through `test/helpers/font_tables.dart`.
///
/// The strings' half of the rule, no straight `'` in a printed word, is in
/// `copy_rules_test.dart`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/font_tables.dart';

/// The two glyphs redrawn, by codepoint.
const _quotes = {0x2019: '’', 0x2018: '‘'};

void main() {
  final serifs =
      Directory('assets/fonts')
          .listSync()
          .whereType<File>()
          .where((f) => f.uri.pathSegments.last.startsWith('Spectral-'))
          .where((f) => f.path.toLowerCase().endsWith('.ttf'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('the app bundles every Spectral weight it names', () {
    expect(serifs, hasLength(6));
  });

  for (final font in serifs) {
    final name = font.uri.pathSegments.last;
    test('$name draws its single quotes as a dot and a tail', () {
      final tables = FontTables(font.readAsBytesSync());
      final ids = tables.glyphIds(_quotes.keys.toSet());
      for (final MapEntry(key: code, value: glyph) in _quotes.entries) {
        expect(ids[code], isNotNull, reason: '$glyph is missing from $name');
        expect(
          tables.contourCount(ids[code]!),
          2,
          reason:
              '$name draws $glyph as a wedge that reads as a prime. Run '
              '`scripts/curl_spectral_quotes.py` over app/assets/fonts.',
        );
      }
    });
  }
}
