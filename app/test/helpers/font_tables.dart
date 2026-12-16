/// The few TrueType tables the font guards read, in pure Dart.
///
/// A font parser dependency to check a dozen glyphs would be the heavier thing
/// to trust, so this reads only what the guards ask: which glyph a codepoint
/// maps to (`cmap`) and how many contours a simple glyph is drawn with
/// (`head`, `loca`, `glyf`).
library;

import 'dart:typed_data';

/// One bundled font's bytes, read on demand.
class FontTables {
  FontTables(Uint8List bytes)
    : _bytes = bytes,
      _data = ByteData.sublistView(bytes);

  final Uint8List _bytes;
  final ByteData _data;

  /// The offset of the table tagged [tag], or -1 when the font has none.
  int _table(String tag) {
    final count = _data.getUint16(4);
    for (var i = 0; i < count; i++) {
      final record = 12 + i * 16;
      final name = String.fromCharCodes(_bytes.sublist(record, record + 4));
      if (name == tag) return _data.getUint32(record + 8);
    }
    return -1;
  }

  /// The glyph id each of [codepoints] maps to, across every format 4 (BMP)
  /// and format 12 (full-range) `cmap` subtable. A codepoint the font does
  /// not carry is absent from the map.
  Map<int, int> glyphIds(Set<int> codepoints) {
    final found = <int, int>{};
    final cmap = _table('cmap');
    if (cmap < 0) return found;
    final subtables = _data.getUint16(cmap + 2);
    for (var i = 0; i < subtables; i++) {
      final record = cmap + 4 + i * 8;
      final subtable = cmap + _data.getUint32(record + 4);
      switch (_data.getUint16(subtable)) {
        case 4:
          found.addAll(_format4(subtable, codepoints));
        case 12:
          found.addAll(_format12(subtable, codepoints));
      }
    }
    return found;
  }

  /// How many contours glyph [id] is drawn with: -1 for a composite, 0 for
  /// an empty glyph.
  int contourCount(int id) {
    final head = _table('head');
    final loca = _table('loca');
    final glyf = _table('glyf');
    final long = _data.getInt16(head + 50) == 1;
    final start = long
        ? _data.getUint32(loca + id * 4)
        : _data.getUint16(loca + id * 2) * 2;
    final end = long
        ? _data.getUint32(loca + (id + 1) * 4)
        : _data.getUint16(loca + (id + 1) * 2) * 2;
    if (end == start) return 0;
    return _data.getInt16(glyf + start);
  }

  Map<int, int> _format4(int subtable, Set<int> wanted) {
    final found = <int, int>{};
    final segCountX2 = _data.getUint16(subtable + 6);
    final endCodes = subtable + 14;
    final startCodes = endCodes + segCountX2 + 2;
    final idDeltas = startCodes + segCountX2;
    final idRangeOffsets = idDeltas + segCountX2;

    for (final code in wanted) {
      if (code > 0xFFFF) continue;
      for (var s = 0; s < segCountX2 ~/ 2; s++) {
        if (_data.getUint16(endCodes + s * 2) < code) continue;
        if (_data.getUint16(startCodes + s * 2) > code) break;
        final rangeOffset = _data.getUint16(idRangeOffsets + s * 2);
        final int glyph;
        if (rangeOffset == 0) {
          glyph = (code + _data.getInt16(idDeltas + s * 2)) & 0xFFFF;
        } else {
          final start = _data.getUint16(startCodes + s * 2);
          final at = idRangeOffsets + s * 2 + rangeOffset + (code - start) * 2;
          if (at + 1 >= _data.lengthInBytes) break;
          final raw = _data.getUint16(at);
          glyph = raw == 0
              ? 0
              : (raw + _data.getInt16(idDeltas + s * 2)) & 0xFFFF;
        }
        if (glyph != 0) found[code] = glyph;
        break;
      }
    }
    return found;
  }

  Map<int, int> _format12(int subtable, Set<int> wanted) {
    final found = <int, int>{};
    final groups = _data.getUint32(subtable + 12);
    for (var g = 0; g < groups; g++) {
      final group = subtable + 16 + g * 12;
      final start = _data.getUint32(group);
      final end = _data.getUint32(group + 4);
      final startGlyph = _data.getUint32(group + 8);
      for (final code in wanted) {
        if (code < start || code > end) continue;
        final glyph = startGlyph + (code - start);
        if (glyph != 0) found[code] = glyph;
      }
    }
    return found;
  }
}
