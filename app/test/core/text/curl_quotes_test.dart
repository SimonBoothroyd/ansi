import 'package:ansi/core/text/curl_quotes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a quoted label opens and closes', () {
    expect(
      curlQuotes('"Whisk the gravy" (Gravy) and "Pour the batter" overlap.'),
      '“Whisk the gravy” (Gravy) and “Pour the batter” overlap.',
    );
  });

  test('an apostrophe closes; a single quote after a space opens', () {
    expect(curlQuotes("The oven can't do both."), 'The oven can’t do both.');
    expect(curlQuotes("the 'low' ring"), 'the ‘low’ ring');
  });

  test('a quote after a bracket or a dash opens', () {
    expect(curlQuotes('("Gravy")'), '(“Gravy”)');
    expect(curlQuotes('two jobs—"Stir"'), 'two jobs—“Stir”');
  });

  test('text without quotes comes back as it was', () {
    const plain = 'Ada has two jobs at 13:27.';
    expect(identical(curlQuotes(plain), plain), isTrue);
  });
}
