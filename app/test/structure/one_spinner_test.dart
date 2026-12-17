/// Structural test: every spinner in the app is `AnsiSpinner`.
///
/// `FCircularProgress` turns its glyph about the centre of its own box, so a
/// call site that squeezes it into a smaller box (`SizedBox(width: 14, …)`
/// round an 18 px glyph) moves the ring's centre off the pivot and it wobbles
/// as it turns. `lib/shared/ansi_spinner.dart` is sized by its variant and
/// keeps the glyph centred whatever box it is given; its own test proves the
/// geometry. This guard keeps every call site on it.
///
/// **What it checks.** Every `.dart` file under `lib/`, comments and strings
/// blanked ([blankNonCode]), for any construction of `FCircularProgress` —
/// the plain, `.loader` and `.pinwheel` forms alike — outside the shared file.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_scan.dart';

const _theSpinner = 'lib/shared/ansi_spinner.dart';

/// The offsets in [text] where an `FCircularProgress` is built.
List<int> bareSpinnersIn(String text) => [
  for (final m in RegExp(r'\bFCircularProgress\s*[(.]').allMatches(text))
    m.start,
];

void main() {
  test('the scan catches the shape it exists for, and accepts the fix', () {
    const bad = '''
const a = SizedBox(width: 14, height: 14, child: FCircularProgress());
const b = FCircularProgress.pinwheel();
''';
    expect(bareSpinnersIn(blankNonCode(bad)), hasLength(2));

    const fixed = '''
const a = AnsiSpinner(size: FCircularProgressSizeVariant.xs);
''';
    expect(bareSpinnersIn(blankNonCode(fixed)), isEmpty);

    const prose = '''
/// Never a bare FCircularProgress() in a SizedBox.
const hint = 'FCircularProgress()';
''';
    expect(bareSpinnersIn(blankNonCode(prose)), isEmpty);
  });

  test('the shared spinner exists', () {
    expect(
      File(_theSpinner).existsSync(),
      isTrue,
      reason: '$_theSpinner moved',
    );
  });

  test('no file in lib/ builds its own spinner', () {
    final files = dartFiles(Directory('lib'));
    expect(files, isNotEmpty, reason: 'no lib sources found — broken glob?');

    final violations = <String>[];
    for (final file in files) {
      if (file.path == _theSpinner) continue;
      final source = file.readAsStringSync();
      for (final at in bareSpinnersIn(blankNonCode(source))) {
        violations.add('${file.path}:${lineOf(source, at)}');
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          'a bare FCircularProgress wobbles in a box smaller than its glyph. '
          'Use AnsiSpinner(size: …) from $_theSpinner:\n'
          '${violations.join('\n')}',
    );
  });
}
