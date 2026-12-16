/// The one-field prompt (`promptForText`) keeps a phone's size on a wide
/// screen: one line and two buttons do not stretch to the dialog's full
/// width.
library;

import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/books/presentation/text_prompt.dart';
import 'package:ansi/shared/ansi_modals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import '../../helpers/forui_semantics.dart';

void _window(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<double> _promptWidth(WidgetTester tester) async {
  filterForuiSemanticsAssertions();
  await tester.pumpWidget(
    FTheme(
      data: ansiThemeData(),
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => promptForText(
              context,
              title: 'Someone else',
              hint: 'Their name',
              confirm: 'Add',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  // The field spans the dialog's content, so its width is the dialog's less
  // its padding.
  return tester.getSize(find.byType(FTextField)).width;
}

void main() {
  testWidgets('on a tablet the prompt is a phone’s width, not the dialog’s', (
    tester,
  ) async {
    _window(tester, const Size(1032, 1376));
    expect(await _promptWidth(tester), lessThan(kAnsiPromptWidth));
  });

  testWidgets('on a phone it is the width it always was', (tester) async {
    _window(tester, const Size(402, 874));
    // Bounded by the phone, not by the prompt's own cap.
    expect(await _promptWidth(tester), greaterThan(250));
  });
}
