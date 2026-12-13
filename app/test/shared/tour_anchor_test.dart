/// The anchor registry: one id is one place. Two anchors mounted with one id
/// are reported in debug; an anchor swapped for its replacement within one
/// frame, or moved in the tree, is not a duplicate.
library;

import 'package:ansi/shared/tour_anchor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

Widget _box(String key) => SizedBox(key: ValueKey(key), width: 10, height: 10);

/// Hands the test the registry the anchors below it use.
Widget _host(Widget child, void Function(TourAnchorRegistry) expose) =>
    ProviderScope(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Consumer(
          builder: (context, ref, _) {
            expose(ref.read(tourAnchorsProvider));
            return child;
          },
        ),
      ),
    );

void main() {
  testWidgets('two anchors mounted with one id are reported', (tester) async {
    late TourAnchorRegistry registry;
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            TourAnchor(id: 'x', child: _box('a')),
            TourAnchor(id: 'x', child: _box('b')),
            TourAnchor(id: 'x', child: _box('c')),
          ],
        ),
        (r) => registry = r,
      ),
    );

    final error = tester.takeException();
    expect(error, isA<FlutterError>());
    expect('$error', contains('3 TourAnchors carry the id "x"'));
    // Reported once for the frame, not once per extra anchor.
    expect(tester.takeException(), isNull);
    expect(registry['x'], isNotNull);
  });

  testWidgets('an anchor replaced in one frame is not a duplicate, even when '
      'the new one mounts before the old one leaves', (tester) async {
    late TourAnchorRegistry registry;
    final wide = ValueNotifier(false);
    addTearDown(wide.dispose);
    // Two builders on one notifier at different depths: the shallower
    // rebuilds first, so the new anchor registers while the old is still in
    // the tree, as the side nav does against the bottom bar.
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            ValueListenableBuilder(
              valueListenable: wide,
              builder: (_, w, _) => w
                  ? TourAnchor(id: 'nav', child: _box('side'))
                  : const SizedBox.shrink(),
            ),
            Padding(
              padding: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.zero,
                child: ValueListenableBuilder(
                  valueListenable: wide,
                  builder: (_, w, _) => w
                      ? const SizedBox.shrink()
                      : TourAnchor(id: 'nav', child: _box('bar')),
                ),
              ),
            ),
          ],
        ),
        (r) => registry = r,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(registry['nav']?.widget, isA<TourAnchor>());

    wide.value = true;
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byWidget(registry['nav']!.widget),
        matching: find.byKey(const ValueKey('side')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an anchor moved in the tree stays registered', (tester) async {
    late TourAnchorRegistry registry;
    final key = GlobalKey();
    Widget at({required bool left}) => _host(
      Row(
        children: [
          SizedBox(
            child: left
                ? TourAnchor(key: key, id: 'm', child: _box('m'))
                : null,
          ),
          SizedBox(
            child: left
                ? null
                : TourAnchor(key: key, id: 'm', child: _box('m')),
          ),
        ],
      ),
      (r) => registry = r,
    );

    await tester.pumpWidget(at(left: true));
    await tester.pumpWidget(at(left: false));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(registry['m'], isNotNull);
  });

  testWidgets('an anchor that leaves is forgotten', (tester) async {
    late TourAnchorRegistry registry;
    await tester.pumpWidget(
      _host(TourAnchor(id: 'gone', child: _box('g')), (r) => registry = r),
    );
    expect(registry['gone'], isNotNull);

    await tester.pumpWidget(_host(_box('g'), (r) => registry = r));
    expect(registry['gone'], isNull);
  });
}
