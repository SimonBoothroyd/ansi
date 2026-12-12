/// The how-to for a household's Claude key: its words are written once, in
/// [ClaudeHowTo], and the sheet a keyless Claude door opens ends in the way
/// to Account → Claude. Each of the four doors opening it is tested beside
/// that door's own tests.
library;

import 'dart:io';

import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/claude_key_repository.dart';
import 'package:ansi/features/account/presentation/claude_view.dart';
import 'package:ansi/shared/claude_how_to.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../helpers/forui_semantics.dart';

Future<GoRouter> _pump(WidgetTester tester, ClaudeKey? key) async {
  filterForuiSemanticsAssertions();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => FScaffold(
          child: Center(
            child: FButton(
              onPress: () => openClaudeDoor(
                context,
                () => GoRouter.of(context).go('/feature'),
              ),
              child: const Text('A Claude door'),
            ),
          ),
        ),
      ),
      GoRoute(path: '/feature', builder: (_, _) => const Text('the feature')),
      GoRoute(path: kClaudeRoute, builder: (_, _) => const Text('the screen')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [claudeKeyProvider.overrideWithValue(key)],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => FTheme(
          data: ansiThemeData(),
          child: FToaster(child: child!),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('a keyless door opens the sheet, which leads to Account', (
    tester,
  ) async {
    await _pump(tester, ClaudeKey.none);
    await tester.tap(find.text('A Claude door'));
    await tester.pumpAndSettle();

    expect(find.text('Claude needs a key'), findsOneWidget);
    expect(find.byType(ClaudeHowTo), findsOneWidget);
    expect(find.text('the feature'), findsNothing);

    await tester.ensureVisible(find.text('Set up in Account'));
    await tester.tap(find.text('Set up in Account'));
    await tester.pumpAndSettle();
    expect(find.text('the screen'), findsOneWidget);
    expect(find.text('Claude needs a key'), findsNothing);
  });

  testWidgets('a door with a key, or one not yet synced, opens the feature', (
    tester,
  ) async {
    for (final key in [
      const ClaudeKey(state: ClaudeKeyState.set, last4: 'ab12'),
      const ClaudeKey(state: ClaudeKeyState.refused, last4: 'ab12'),
      null,
    ]) {
      await _pump(tester, key);
      await tester.tap(find.text('A Claude door'));
      await tester.pumpAndSettle();
      expect(find.text('the feature'), findsOneWidget, reason: '$key');
    }
  });

  test('the how-to words are written once, in one file', () {
    final hits = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('brings its own Anthropic key'))
          f.path,
    ];
    expect(hits, ['lib/shared/claude_how_to.dart']);
  });
}
