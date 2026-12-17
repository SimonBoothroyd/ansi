/// The banner's two release words: the strip when a new Ansi is ready, and
/// the refused banner's reload line when a newer Ansi is live.
library;

import 'package:ansi/core/sync/dropped_write.dart';
import 'package:ansi/core/sync/sync_health.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/release/presentation/release_watch.dart';
import 'package:ansi/shared/sync_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class _StubWatch extends ReleaseWatch {
  _StubWatch(this._notice, this._reloads);

  final ReleaseNotice _notice;
  final List<String> _reloads;

  @override
  ReleaseNotice build() => _notice;

  @override
  void reloadWhenSafe() => _reloads.add(_notice.live!);
}

final _drop = DroppedWrite(
  table: 'recipe',
  op: 'put',
  rowId: 'f1',
  code: '42501',
  message: 'new row violates row-level security policy',
  at: DateTime(2026, 12, 17, 9),
);

/// Pumps the banner over [health] and [notice]; returns the reloads asked
/// for.
Future<List<String>> _pump(
  WidgetTester tester, {
  required SyncHealth health,
  required ReleaseNotice notice,
}) async {
  final reloads = <String>[];
  final watch = _StubWatch(notice, reloads);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // ignore: scoped_providers_should_specify_dependencies, root test scope
        syncHealthProvider.overrideWith((ref) => Stream.value(health)),
        // ignore: scoped_providers_should_specify_dependencies, root test scope
        releaseWatchProvider.overrideWith(() => watch),
      ],
      child: MaterialApp(
        home: FTheme(
          data: ansiThemeData(),
          child: const AnsiSyncBannerOver(child: SizedBox.expand()),
        ),
      ),
    ),
  );
  await tester.pump();
  return reloads;
}

void main() {
  const outdated = ReleaseNotice(live: '0.48.0');

  testWidgets('a new release on a healthy sync: the strip, and Reload '
      'reloads', (tester) async {
    final reloads = await _pump(
      tester,
      health: const SyncSettled(null),
      notice: outdated,
    );
    expect(find.text('A new Ansi is ready.'), findsOneWidget);
    expect(
      find.text('Reload to get it. Everything you’ve saved stays.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Reload'));
    expect(reloads, ['0.48.0']);
  });

  testWidgets('waiting for a safe moment, the strip says so and offers no '
      'second tap', (tester) async {
    await _pump(
      tester,
      health: const SyncWaiting(queued: 1),
      notice: const ReleaseNotice(live: '0.48.0', waiting: true),
    );
    expect(find.text('Reloading once this is saved…'), findsOneWidget);
    expect(find.text('Reload'), findsNothing);
  });

  testWidgets('no new release: no strip', (tester) async {
    await _pump(
      tester,
      health: const SyncSettled(null),
      notice: ReleaseNotice.none,
    );
    expect(find.text('A new Ansi is ready.'), findsNothing);
  });

  testWidgets('a refused change with a newer Ansi live: the reload line, '
      'and Reload reloads', (tester) async {
    final reloads = await _pump(
      tester,
      health: SyncRefused([_drop]),
      notice: outdated,
    );
    expect(find.text('1 change didn’t sync.'), findsOneWidget);
    expect(find.text(ansiUpdatedLine), findsOneWidget);
    expect(
      find.text('Ansi has been updated. Reload, then do it again.'),
      findsOneWidget,
    );
    expect(find.text('A new Ansi is ready.'), findsNothing);
    await tester.tap(find.text('Reload'));
    expect(reloads, ['0.48.0']);
  });

  testWidgets('a refused change with this build live: today’s banner', (
    tester,
  ) async {
    await _pump(
      tester,
      health: SyncRefused([_drop]),
      notice: ReleaseNotice.none,
    );
    expect(find.text('1 change didn’t sync.'), findsOneWidget);
    expect(find.text('Show me'), findsOneWidget);
    expect(find.text(ansiUpdatedLine), findsNothing);
  });
}
