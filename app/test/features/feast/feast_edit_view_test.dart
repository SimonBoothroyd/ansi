/// *Edit plan* on the page: a step dragged takes the time that fits, a clash
/// waits for the cook, one step's sheet changes everything on it, steps are
/// added and taken out, and what is cooking is locked.
library;

import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fonts.dart';
import '../../helpers/forui_semantics.dart';
import 'feast_kitchen.dart';

/// A phone tall enough to show every step, so a drag never scrolls.
const _tall = Size(390, 1600);

DateTime _at(int hour, int minute) => DateTime(2026, 12, 25, hour, minute);

final DateTime _dayBefore = DateTime(2026, 12, 24, 18);

/// 13:10: the nut roast is in and the potatoes are on.
FeastLive _cooking() => FeastLive(
  ticks: {
    for (final id in ['peel', 'heat', 'press']) id: _at(12, 56),
  },
  starts: {'heat': _at(12, 40), 'nut-in': _at(13, 0), 'boil': _at(13, 3)},
);

Finder _key(String k) => find.byKey(ValueKey(k));

Finder _in(String key, String text) => find.descendant(
  of: _key(key),
  matching: find.textContaining(text, findRichText: true),
);

Future<void> _edit(
  WidgetTester tester,
  FeastKitchen kitchen, {
  DateTime? now,
  Size window = _tall,
}) async {
  filterForuiSemanticsAssertions();
  await pumpFeastKitchen(tester, window, kitchen, now: now ?? _dayBefore);
  await tester.tap(_key('feast-edit-open'));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Drags the step [id] by its grip to just above [above].
Future<void> _drag(WidgetTester tester, String id, {required String above}) =>
    _dragTo(tester, id, tester.getTopLeft(_key('feast-edit-$above')).dy - 6);

Future<void> _dragTo(WidgetTester tester, String id, double dy) async {
  final grip = find.descendant(
    of: _key('feast-edit-$id'),
    matching: find.byType(ReorderableDragStartListener),
  );
  final row = tester.getRect(_key('feast-edit-$id'));
  final from = tester.getCenter(grip);
  final hand = await tester.startGesture(from);
  await tester.pump(const Duration(milliseconds: 100));
  // A hand moves through the rows, not over them.
  final by = (dy - row.top) / 20;
  for (var i = 0; i < 20; i++) {
    await hand.moveBy(Offset(0, by));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
  await hand.up();
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  setUpAll(() async {
    await loadAnsiFonts();
    await loadLucideIcons();
  });

  testWidgets('ahead of the day a step dragged up takes the time that fits, '
      'says so, and Undo puts it back', (tester) async {
    for (final window in [_tall, const Size(1180, 1600)]) {
      final kitchen = FeastKitchen();
      await _edit(tester, kitchen, window: window);
      expect(tester.takeException(), isNull);
      // Above the oven warming, below the potatoes peeled 12:20 to 12:35.
      await _drag(tester, 'gravy', above: 'heat');
      expect(_key('feast-edit-clash'), findsNothing);
      expect(kitchen.edits.single.keys, ['gravy']);
      expect(kitchen.edits.single['gravy']!.start, 12 * 60 + 35);
      expect(_in('feast-edit-gravy', '12:35'), findsOneWidget);
      expect(_in('feast-edit-gravy', '13:40'), findsOneWidget);
      expect(
        _in('feast-said', 'Gravy now at 12:35. Dinner still at 14:30.'),
        findsOneWidget,
      );
      await _tap(tester, 'feast-said-undo');
      expect(kitchen.live.edits, isEmpty);
      expect(_in('feast-edit-gravy', '12:35'), findsNothing);
      await _done(tester);
    }
  });

  testWidgets('what is done is gone and what is cooking is locked; Done goes '
      'back to the steps', (tester) async {
    await _edit(tester, FeastKitchen(_cooking()), now: _at(13, 10));
    expect(_key('feast-edit-peel'), findsNothing);
    expect(_key('feast-edit-nut-in'), findsNothing);
    expect(_in('feast-edit-nut-in-out', 'cooking'), findsOneWidget);
    expect(
      find.descendant(
        of: _key('feast-edit-nut-in-out'),
        matching: find.byType(ReorderableDragStartListener),
      ),
      findsNothing,
    );
    await tester.tap(_key('feast-edit-nut-in-out'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_key('feast-edit-save'), findsNothing);
    await _tap(tester, 'feast-edit-done');
    expect(_key('feast-edit'), findsNothing);
    expect(_key('feast-steps'), findsOneWidget);
    await _done(tester);
  });

  group('a move that clashes', () {
    Future<FeastKitchen> clash(WidgetTester tester) async {
      final kitchen = FeastKitchen(_cooking());
      await _edit(tester, kitchen, now: _at(13, 10));
      await _drag(tester, 'gravy', above: 'boil-out');
      expect(_key('feast-edit-clash'), findsOneWidget);
      expect(
        _in('feast-edit-clash', 'Drain the potatoes and shake them rough'),
        findsOneWidget,
      );
      expect(kitchen.edits, isEmpty, reason: 'it waits for the cook');
      return kitchen;
    }

    testWidgets('moves to the nearest time that works', (tester) async {
      final kitchen = await clash(tester);
      expect(find.text('Move to 13:17'), findsOneWidget);
      await _tap(tester, 'feast-edit-move');
      expect(kitchen.edits.single['gravy']!.start, 13 * 60 + 17);
      expect(_key('feast-edit-clash'), findsNothing);
      await _done(tester);
    });

    testWidgets('or goes back, with nothing written', (tester) async {
      final kitchen = await clash(tester);
      await _tap(tester, 'feast-edit-back');
      expect(kitchen.edits, isEmpty);
      expect(_key('feast-edit-clash'), findsNothing);
      expect(_in('feast-edit-gravy', '13:40'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('or is kept anyway', (tester) async {
      final kitchen = await clash(tester);
      await _tap(tester, 'feast-edit-keep');
      expect(kitchen.edits.single['gravy']!.start, 13 * 60 + 10);
      await _done(tester);
    });
  });

  testWidgets('one step’s sheet: its words, time, length, place and what it '
      'needs', (tester) async {
    final kitchen = FeastKitchen();
    await _edit(tester, kitchen);
    await _tap(tester, 'feast-edit-gravy');
    await tester.enterText(
      find.descendant(
        of: _key('feast-edit-words'),
        matching: find.byType(EditableText),
      ),
      'Whisk the gravy',
    );
    Finder more(String line) => find
        .descendant(
          of: _key('feast-edit-$line'),
          matching: find.byType(GestureDetector),
        )
        .last;
    await tester.tap(more('start'));
    await tester.pump();
    await tester.tap(more('minutes'));
    await tester.pump();
    expect(find.text('13:41'), findsOneWidget);
    expect(find.text('11 min'), findsOneWidget);
    expect(find.text('13:52'), findsOneWidget, reason: 'and so done at');
    await _tap(tester, 'feast-edit-where');
    await _tap(tester, 'feast-edit-at-Hob · ring 3');
    await _tap(tester, 'feast-edit-needs');
    await _tap(tester, 'feast-edit-need-peel');
    await _tap(tester, 'feast-edit-save');
    final gravy = kitchen.edits.single['gravy']!;
    expect(gravy.label, 'Whisk the gravy');
    expect((gravy.start, gravy.minutes), (13 * 60 + 41, 11));
    expect(gravy.station, const HobStation(ring: 3));
    expect(gravy.after, ['peel']);
    await _done(tester);
  });

  testWidgets('holding + keeps the time going', (tester) async {
    await _edit(tester, FeastKitchen());
    await _tap(tester, 'feast-edit-gravy');
    final stepper = tester.getRect(_key('feast-edit-start'));
    final hand = await tester.startGesture(
      stepper.centerRight - const Offset(12, 0),
    );
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    await hand.up();
    await tester.pumpAndSettle();
    expect(find.text('13:51'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('a step added is on the plan, for the dish it is for', (
    tester,
  ) async {
    final kitchen = FeastKitchen();
    await _edit(tester, kitchen);
    await _tap(tester, 'feast-edit-add');
    // Nothing to save until it says what to do.
    await _tap(tester, 'feast-edit-save');
    expect(kitchen.edits, isEmpty);
    await tester.enterText(
      find.descendant(
        of: _key('feast-edit-words'),
        matching: find.byType(EditableText),
      ),
      'Warm the plates',
    );
    await tester.pump();
    await _tap(tester, 'feast-edit-dish-gravy');
    await _tap(tester, 'feast-edit-save');
    final own = kitchen.edits.single.values.single!;
    expect((own.label, own.dish), ('Warm the plates', 'gravy'));
    expect(own.kind, FeastTaskKind.hands);
    expect(find.text('Warm the plates'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('removing a step only it covers asks first, and says which', (
    tester,
  ) async {
    final kitchen = FeastKitchen();
    await _edit(tester, kitchen);
    await _tap(tester, 'feast-edit-gravy');
    await _tap(tester, 'feast-edit-remove');
    expect(
      find.text('Nothing else in the plan covers step 1 of Gravy.'),
      findsOneWidget,
    );
    expect(kitchen.edits, isEmpty);
    await tester.tap(find.text('Remove it'));
    await tester.pumpAndSettle();
    expect(kitchen.edits.single, {'gravy': null});
    expect(_key('feast-edit-gravy'), findsNothing);
    expect(
      _in('feast-said', 'Step removed. Dinner still at 14:30.'),
      findsOneWidget,
    );
    await _done(tester);
  });
}
