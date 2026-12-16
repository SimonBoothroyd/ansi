/// Straight quotes as the printed page has them (pure Dart), for words the
/// app shows but did not write: the feast checker's sentences quote a task's
/// label in `"…"`, because the model reads them that way. Only the display
/// curls them; the stored text keeps its straight quotes.
library;

final _opensAfter = RegExp(r'[\s(\[{—–-]');

/// [text] with `"` and `'` turned to “ ” and ‘ ’: a quote at the start or
/// after a space, a bracket or a dash opens, any other closes, so an
/// apostrophe (`can't`) is a closing ’.
String curlQuotes(String text) {
  if (!text.contains('"') && !text.contains("'")) return text;
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c != '"' && c != "'") {
      out.write(c);
      continue;
    }
    final opens = i == 0 || _opensAfter.hasMatch(text[i - 1]);
    out.write(switch ((c, opens)) {
      ('"', true) => '“',
      ('"', false) => '”',
      (_, true) => '‘',
      _ => '’',
    });
  }
  return out.toString();
}
