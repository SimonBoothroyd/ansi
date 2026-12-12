/// Account → Claude: the status for each state, a write-only paste field,
/// Remove, and the how-to embedded from the one shared widget.
library;

import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/claude_key_repository.dart';
import 'package:ansi/features/account/presentation/claude_view.dart';
import 'package:ansi/shared/claude_how_to.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../helpers/forui_semantics.dart';

class _FakeKeys implements ClaudeKeyRepository {
  final sent = <String>[];
  int removed = 0;
  ClaudeProblem? refuse;

  @override
  Stream<ClaudeKey?> watchKey() => const Stream.empty();

  @override
  Future<void> setKey(String key) async {
    if (refuse case final p?) throw ClaudeKeyException(p);
    sent.add(key);
  }

  @override
  Future<void> removeKey() async => removed++;
}

Future<_FakeKeys> _pump(WidgetTester tester, ClaudeKey key) async {
  filterForuiSemanticsAssertions();
  tester.view.physicalSize = const Size(1290, 3600);
  addTearDown(tester.view.resetPhysicalSize);
  final repo = _FakeKeys();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        claudeKeyRepositoryProvider.overrideWithValue(repo),
        claudeKeyProvider.overrideWithValue(key),
      ],
      child: MaterialApp(
        home: const ClaudeView(),
        builder: (context, child) => FTheme(
          data: ansiThemeData(),
          child: FToaster(child: child!),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

String _status(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('claude-status'))).data!;

void main() {
  testWidgets('the status line says each state', (tester) async {
    for (final (key, words) in [
      (ClaudeKey.none, 'none'),
      (
        const ClaudeKey(state: ClaudeKeyState.set, last4: 'ab12'),
        'set · ends in ab12',
      ),
      (
        const ClaudeKey(state: ClaudeKeyState.refused, last4: 'ab12'),
        'refused by Anthropic',
      ),
      (
        const ClaudeKey(state: ClaudeKeyState.noCredit, last4: 'ab12'),
        'out of credit',
      ),
      (
        const ClaudeKey(state: ClaudeKeyState.unreadable, last4: 'ab12'),
        'paste it again',
      ),
    ]) {
      await _pump(tester, key);
      expect(_status(tester), words);
      expect(
        find.text('Remove key'),
        key.isSet ? findsOneWidget : findsNothing,
        reason: words,
      );
    }
  });

  testWidgets('a pasted key goes up once, and the field forgets it', (
    tester,
  ) async {
    final repo = await _pump(tester, ClaudeKey.none);
    final field = find.byKey(const ValueKey('claude-key-field'));
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)),
          )
          .obscureText,
      isTrue,
    );

    await tester.enterText(field, ' sk-ant-secret ');
    await tester.pump();
    await tester.tap(find.text('Save key'));
    await tester.pumpAndSettle();

    expect(repo.sent, ['sk-ant-secret']);
    expect(find.text('Key saved.'), findsOneWidget);
    expect(find.textContaining('sk-ant-secret'), findsNothing);
  });

  testWidgets('a key Anthropic refuses says so under the field', (
    tester,
  ) async {
    final repo = await _pump(tester, ClaudeKey.none)
      ..refuse = ClaudeProblem.refused;
    await tester.enterText(
      find.byKey(const ValueKey('claude-key-field')),
      'sk-ant-bad',
    );
    await tester.pump();
    await tester.tap(find.text('Save key'));
    await tester.pumpAndSettle();

    expect(repo.sent, isEmpty);
    expect(find.text('Anthropic didn’t accept that key.'), findsOneWidget);
  });

  testWidgets('Remove asks, in an ordinary confirm, then removes', (
    tester,
  ) async {
    final repo = await _pump(
      tester,
      const ClaudeKey(state: ClaudeKeyState.set, last4: 'ab12'),
    );
    await tester.tap(find.text('Remove key'));
    await tester.pumpAndSettle();
    expect(find.text('Remove the Claude key?'), findsOneWidget);
    final confirm = tester.widget<FButton>(
      find.ancestor(of: find.text('Remove'), matching: find.byType(FButton)),
    );
    expect(confirm.variant, isNot(FButtonVariant.destructive));

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(repo.removed, 1);
    expect(find.text('Key removed.'), findsOneWidget);
  });

  testWidgets('the how-to is the shared widget, without the Account button', (
    tester,
  ) async {
    await _pump(tester, ClaudeKey.none);
    expect(find.byType(ClaudeHowTo), findsOneWidget);
    expect(find.text('Set up in Account'), findsNothing);
  });
}
