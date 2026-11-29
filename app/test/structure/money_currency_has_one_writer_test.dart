// Structural: exactly one file under lib/ sets the money currency.
//
// Every money figure prints in `moneyCurrency` (`core/money.dart`), the
// household's currency. The app root copies it from the household row and
// re-mounts everything under it when it changes, so no screen holds a figure
// in the old sign. A second writer would be a second source of truth for
// "what currency is this household in", and the screens it changed would not
// be rebuilt.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_scan.dart';

/// The one file allowed to set it, relative to `app/`.
const _theWriter = 'lib/app.dart';

void main() {
  test('structural: only app.dart calls setMoneyCurrency', () {
    final writers = <String>[];
    for (final file in dartFiles(Directory('lib'))) {
      final source = blankNonCode(file.readAsStringSync());
      for (final m in RegExp(r'\bsetMoneyCurrency\s*\(').allMatches(source)) {
        // The definition itself.
        if (file.path.endsWith('core/money.dart') &&
            source.substring(0, m.start).trimRight().endsWith('void')) {
          continue;
        }
        writers.add('${file.path}:${lineOf(source, m.start)}');
      }
    }
    expect(writers, hasLength(1), reason: 'writers: $writers');
    expect(writers.single, startsWith(_theWriter));
  });
}
