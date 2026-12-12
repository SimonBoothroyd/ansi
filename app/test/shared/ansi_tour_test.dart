/// The tour engine: steps in order, the hole round a named anchor, the
/// centred card when the anchor never comes, skip and back, reduced motion.
library;

import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/shared/ansi_tour.dart';
import 'package:ansi/shared/tour_anchor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// A page of 80 × 40 anchor boxes, each id at its offset.
class _Page extends StatelessWidget {
  const _Page(this.anchors);

  final Map<String, Offset> anchors;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final MapEntry(key: id, value: at) in anchors.entries)
        Positioned(
          left: at.dx,
          top: at.dy,
          child: TourAnchor(
            id: id,
            child: SizedBox(key: ValueKey(id), width: 80, height: 40),
          ),
        ),
    ],
  );
}

late GoRouter _router;

Widget _host({bool reduced = false}) {
  _router = GoRouter(
    initialLocation: '/',
    routes: [
      ShellRoute(
        builder: (context, state, child) => AnsiTourOverlay(child: child),
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const _Page({'a': Offset(20, 100), 'b': Offset(220, 300)}),
          ),
          GoRoute(
            path: '/week',
            builder: (_, _) => const _Page({'w': Offset(200, 420)}),
          ),
        ],
      ),
    ],
  );
  addTearDown(_router.dispose);
  return ProviderScope(
    child: MaterialApp.router(
      routerConfig: _router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: FTheme(data: ansiThemeData(), child: child!),
      ),
    ),
  );
}

AnsiTourStep _step(String title, {String? anchor, String? route}) =>
    AnsiTourStep(
      kicker: 'k',
      title: title,
      line: const TextSpan(text: 'line'),
      skip: 'Skip',
      next: 'Next',
      anchor: anchor,
      route: route,
      progress: (at: 1, of: 3),
    );

AnsiTour _tour(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(AnsiTourOverlay)),
).read(ansiTourProvider.notifier);

Rect? _hole(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is TourScrimPainter,
    ),
  );
  return (paint.painter! as TourScrimPainter).hole;
}

/// Lets a step arrive: its anchor's first look, then the glide.
Future<void> _arrive(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 60));
  await tester.pumpAndSettle();
}

Rect _rectOf(WidgetTester tester, String id) =>
    tester.getRect(find.byKey(ValueKey(id)));

void main() {
  testWidgets('steps run in order, Next ends the last, and the end is told', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    bool? ended;
    _tour(tester).start([
      _step('One', anchor: 'a'),
      _step('Two'),
      _step('Three'),
    ], onEnd: ({required finished}) => ended = finished);
    await _arrive(tester);
    expect(find.text('One'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await _arrive(tester);
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One'), findsNothing);

    await tester.tap(find.text('Next'));
    await _arrive(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Three'), findsNothing);
    expect(find.byType(TourCardView), findsNothing);
    expect(ended, isTrue);
  });

  testWidgets('the hole is the anchor, measured, with a little room', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    _tour(tester).start([_step('One', anchor: 'a')]);
    await _arrive(tester);

    expect(_hole(tester), _rectOf(tester, 'a').inflate(4));
  });

  testWidgets('a step goes to its route before it looks for the anchor', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    _tour(tester).start([_step('Week', anchor: 'w', route: '/week')]);
    await _arrive(tester);

    expect(_router.state.uri.path, '/week');
    expect(_hole(tester), _rectOf(tester, 'w').inflate(4));
  });

  testWidgets('an anchor that never comes leaves the card centred, and the '
      'tour goes on', (tester) async {
    await tester.pumpWidget(_host());
    _tour(
      tester,
    ).start([_step('Lost', anchor: 'nowhere'), _step('Found', anchor: 'a')]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Still waiting: the dim is up, the card is not.
    expect(find.text('Lost'), findsNothing);

    await tester.pump(kTourAnchorWait);
    await tester.pumpAndSettle();
    expect(find.text('Lost'), findsOneWidget);
    expect(_hole(tester), isNull);
    final card = tester.getRect(find.byType(TourCardView));
    final screen = tester.getRect(find.byType(AnsiTourOverlay));
    expect(card.center.dy, closeTo(screen.center.dy, 1));

    await tester.tap(find.text('Next'));
    await _arrive(tester);
    expect(find.text('Found'), findsOneWidget);
    expect(_hole(tester), isNotNull);
  });

  testWidgets('Skip ends the tour where it stands', (tester) async {
    await tester.pumpWidget(_host());
    bool? ended;
    _tour(tester).start([
      _step('One', anchor: 'a'),
      _step('Two'),
    ], onEnd: ({required finished}) => ended = finished);
    await _arrive(tester);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('One'), findsNothing);
    expect(ended, isFalse);
  });

  testWidgets('the system back gesture skips', (tester) async {
    await tester.pumpWidget(_host());
    bool? ended;
    _tour(tester).start([
      _step('One', anchor: 'a'),
      _step('Two'),
    ], onEnd: ({required finished}) => ended = finished);
    await _arrive(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('One'), findsNothing);
    expect(ended, isFalse);
  });

  testWidgets('a tap on the hole does not reach the control under it', (
    tester,
  ) async {
    var tapped = false;
    _router = GoRouter(
      routes: [
        ShellRoute(
          builder: (context, state, child) => AnsiTourOverlay(child: child),
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Center(
                child: TourAnchor(
                  id: 'a',
                  child: GestureDetector(
                    onTap: () => tapped = true,
                    child: const SizedBox(
                      key: ValueKey('a'),
                      width: 80,
                      height: 40,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(_router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: _router,
          builder: (context, child) =>
              FTheme(data: ansiThemeData(), child: child!),
        ),
      ),
    );
    _tour(tester).start([_step('One', anchor: 'a')]);
    await _arrive(tester);
    await tester.tapAt(_rectOf(tester, 'a').center);
    await tester.pump();

    expect(tapped, isFalse);
  });

  group('between two anchors', () {
    Future<Rect?> holeMidGlide(WidgetTester tester) async {
      _tour(
        tester,
      ).start([_step('One', anchor: 'a'), _step('Two', anchor: 'b')]);
      await _arrive(tester);
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      // A quarter of the way through the glide.
      await tester.pump(kTourGlide ~/ 4);
      return _hole(tester);
    }

    testWidgets('the hole glides', (tester) async {
      await tester.pumpWidget(_host());
      final hole = await holeMidGlide(tester);
      final target = _rectOf(tester, 'b').inflate(4);
      expect(hole, isNot(target));
      await tester.pumpAndSettle();
      expect(_hole(tester), target);
    });

    testWidgets('with reduced motion it jumps', (tester) async {
      await tester.pumpWidget(_host(reduced: true));
      final hole = await holeMidGlide(tester);
      expect(hole, _rectOf(tester, 'b').inflate(4));
    });
  });
}
