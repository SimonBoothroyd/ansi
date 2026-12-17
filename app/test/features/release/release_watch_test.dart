/// [ReleaseWatch]: when it asks, and what it does with the answer.
library;

import 'package:ansi/core/sync/dropped_write.dart';
import 'package:ansi/features/release/domain/release.dart';
import 'package:ansi/features/release/presentation/release_watch.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHost implements ReleaseHost {
  _FakeHost(this.live);

  String? live;
  int reads = 0;
  final reloads = <String>[];

  @override
  String? reloadedFor;

  @override
  bool get available => true;

  @override
  Future<String?> liveRelease() async {
    reads++;
    return live;
  }

  @override
  void reloadFor(String release) {
    reloadedFor = release;
    reloads.add(release);
  }
}

({
  ProviderContainer container,
  _FakeHost host,
  void Function({required bool safe}) safe,
})
_watch({String? live = '0.48.0', String running = '0.47.0'}) {
  final host = _FakeHost(live);
  var isSafe = true;
  final container = ProviderContainer(
    overrides: [
      releaseHostProvider.overrideWithValue(host),
      runningReleaseProvider.overrideWithValue(running),
      releaseSafeMomentProvider.overrideWithValue(() => isSafe),
    ],
  )..listen(releaseWatchProvider, (_, _) {});
  return (
    container: container,
    host: host,
    safe: ({required bool safe}) => isSafe = safe,
  );
}

ReleaseNotice _notice(ProviderContainer c) => c.read(releaseWatchProvider);

Future<void> _resume(WidgetTester tester) async {
  tester.binding
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
    ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
    ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a cold start does not ask', (tester) async {
    final w = _watch();
    await tester.pump();
    expect(w.host.reads, 0);
    expect(_notice(w.container).outdated, isFalse);
    w.container.dispose();
  });

  testWidgets('back in front at a safe moment, it reloads onto the live '
      'release', (tester) async {
    final w = _watch();
    await _resume(tester);
    expect(w.host.reloads, ['0.48.0']);
    w.container.dispose();
  });

  testWidgets('back in front over something open, it shows the strip and '
      'does not reload', (tester) async {
    final w = _watch()..safe(safe: false);
    await _resume(tester);
    expect(w.host.reloads, isEmpty);
    expect(_notice(w.container).live, '0.48.0');
    w.container.dispose();
  });

  testWidgets('a tab that already reloaded for this release shows the strip '
      'instead of reloading again', (tester) async {
    final w = _watch();
    w.host.reloadedFor = '0.48.0';
    await _resume(tester);
    expect(w.host.reloads, isEmpty);
    expect(_notice(w.container).outdated, isTrue);
    w.container.dispose();
  });

  testWidgets('the same release does nothing', (tester) async {
    final w = _watch(live: '0.47.0');
    await _resume(tester);
    expect(w.host.reads, 1);
    expect(w.host.reloads, isEmpty);
    expect(_notice(w.container).outdated, isFalse);
    w.container.dispose();
  });

  testWidgets('every half hour in front it asks, and only shows the strip', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final w = _watch();
    await tester.pump(kReleaseCheckEvery);
    expect(w.host.reads, 1);
    expect(w.host.reloads, isEmpty);
    expect(_notice(w.container).live, '0.48.0');
    w.container.dispose();
  });

  testWidgets('a refused write asks at once', (tester) async {
    final w = _watch();
    await tester.pump();
    w.container
        .read(droppedWritesProvider.notifier)
        .dropped(
          DroppedWrite(
            table: 'feast',
            op: 'put',
            rowId: 'f1',
            code: '42501',
            message: 'denied',
            at: DateTime(2026, 12, 17),
          ),
        );
    await tester.pump();
    expect(w.host.reads, 1);
    expect(w.host.reloads, isEmpty);
    expect(_notice(w.container).outdated, isTrue);
    w.container.dispose();
  });

  testWidgets('the strip’s Reload waits for a safe moment, then reloads', (
    tester,
  ) async {
    final w = _watch()..safe(safe: false);
    await w.container
        .read(releaseWatchProvider.notifier)
        .check(ReleaseCheck.timer);
    w.container.read(releaseWatchProvider.notifier).reloadWhenSafe();
    expect(_notice(w.container).waiting, isTrue);
    await tester.pump(ReleaseWatch.waitStep);
    expect(w.host.reloads, isEmpty);

    w.safe(safe: true);
    await tester.pump(ReleaseWatch.waitStep);
    expect(w.host.reloads, ['0.48.0']);
    w.container.dispose();
  });

  testWidgets('a local build never asks', (tester) async {
    final w = _watch(running: '');
    await _resume(tester);
    await tester.pump(kReleaseCheckEvery);
    expect(w.host.reads, 0);
    w.container.dispose();
  });
}
