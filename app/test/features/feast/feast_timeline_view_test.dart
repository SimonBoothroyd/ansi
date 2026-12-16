/// The plan's timeline: frame A on a tablet with a lane per dish, frame C on
/// a phone with the whole plan in one column, the lanes it hides, narrow
/// lanes, a plan kept with its clashes, one the feast has moved on from, a
/// long plan, and the dish palette. Nobody is named anywhere.
library;

import 'dart:math' as math;

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/theme/ansi_tokens.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_timeline.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_dish_palette.dart';
import 'package:ansi/features/feast/presentation/feast_timeline_view.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/shared/ansi_chip.dart';
import 'package:ansi/shared/ansi_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
// Riverpod 3 keeps `Override` in the misc barrel.
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/pump_app.dart';

const _tablet = Size(1180, 820);
const _phone = Size(390, 844);

const _members = [
  Member(id: 'm-ada', displayName: 'Ada'),
  Member(id: 'm-jun', displayName: 'Jun'),
];

final _feast = Feast(
  id: 'f-1',
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60,
  eaterIds: const ['m-ada', 'm-jun'],
  guests: 1,
  cooks: 2,
  dishes: const [],
);

/// Christmas, as a saved plan has it: one oven of two shelves with two
/// sheets each (four places), five rings, and two cooks.
Map<String, Object?> _setup({int dishes = 5}) => {
  'serve_at': '14:00',
  'kitchen': {
    'ovens': [
      {'id': 'oven', 'name': 'the oven', 'shelves': 4},
    ],
    'hob_rings': 5,
  },
  'cooks': 2,
  'dishes': [
    {'id': 'nut', 'title': 'Nut Roast'},
    {'id': 'york', 'title': 'Yorkshire Puddings'},
    {'id': 'stuff', 'title': 'Sage & Onion Stuffing'},
    {'id': 'roast', 'title': 'Roasties'},
    {'id': 'gravy', 'title': 'Easy Vegan Gravy'},
    for (var i = 6; i <= dishes; i++) {'id': 'd$i', 'title': 'Dish $i'},
  ],
};

Map<String, Object?> _task(
  String id,
  String dish,
  String label,
  String start,
  int minutes, {
  bool hands = false,
  Map<String, Object?>? station,
  bool timer = false,
}) => {
  'id': id,
  'dish': dish,
  'label': label,
  'kind': hands ? 'hands' : 'passive',
  'start': start,
  'minutes': minutes,
  'station': ?station,
  'sources': ['step:$id'],
  if (timer)
    'timer': {'low_seconds': minutes * 60, 'high_seconds': minutes * 60},
};

Map<String, Object?> _oven(int place) => {
  'oven': 'oven',
  'shelf': place,
  'temp_c': 200,
};

List<Map<String, Object?>> _tasks() => [
  _task('pre', 'nut', 'Oven heats', '12:25', 15, station: _oven(3)),
  _task('n1', 'nut', 'Mix the nut roast', '12:33', 7, hands: true),
  _task('n2', 'nut', 'Nut roast', '12:47', 60, station: _oven(1), timer: true),
  _task('n3', 'nut', 'Nut roast rests', '13:47', 10, timer: true),
  _task('n4', 'nut', 'Turn out the nut roast', '13:57', 3, hands: true),
  _task('r1', 'roast', 'Oil heats', '12:40', 13, station: _oven(2)),
  _task('r2', 'roast', 'Roasties', '12:53', 62, station: _oven(2), timer: true),
  _task(
    's1',
    'stuff',
    'Fry the onion',
    '12:20',
    3,
    hands: true,
    station: {'hob': 2},
  ),
  _task('s2', 'stuff', 'Roll 18 stuffing balls', '12:48', 12, hands: true),
  _task('s3', 'stuff', 'Stuffing', '13:25', 30, station: _oven(3), timer: true),
  _task('y1', 'york', 'Finish the batter', '13:15', 5, hands: true),
  _task(
    'y2',
    'york',
    'Tins heating',
    '13:20',
    7,
    station: _oven(4),
    timer: true,
  ),
  _task(
    'y3',
    'york',
    'Yorkshires',
    '13:27',
    20,
    station: _oven(4),
    timer: true,
  ),
  _task('y4', 'york', 'Pour the batter', '13:27', 2, hands: true),
  _task(
    'g1',
    'gravy',
    'Whisk the gravy',
    '13:40',
    3,
    hands: true,
    station: {'hob': 1},
  ),
  _task('g2', 'gravy', 'Gravy thickens', '13:43', 10, station: {'hob': 1}),
];

FeastPlanRecord _record({
  List<Map<String, Object?>>? tasks,
  Map<String, Object?>? setup,
  List<Map<String, Object?>>? clashes,
}) => FeastPlanRecord(
  feastId: 'f-1',
  plan: {'tasks': tasks ?? _tasks()},
  setup: setup ?? _setup(),
  fingerprint: 'fp',
  clashes: clashes,
);

List<Override> _overrides({
  FeastPlanRecord? record,
  FeastStanding standing = FeastStanding.planned,
  DateTime? now,
  String? me = 'm-ada',
}) {
  final at = now ?? DateTime(2026, 12, 25, 13, 23);
  return [
    feastByIdProvider('f-1').overrideWith((ref) => Stream.value(_feast)),
    feastPlanRecordProvider(
      'f-1',
    ).overrideWith((ref) => Stream.value(record ?? _record())),
    feastStandingProvider('f-1').overrideWith((ref) => standing),
    todayProvider.overrideWithBuild(
      (ref, notifier) => DateTime(at.year, at.month, at.day),
    ),
    clockProvider.overrideWithValue(() => at),
    currentMemberIdProvider.overrideWithValue(me),
    membersProvider.overrideWith((ref) => Stream.value(_members)),
    weekShapeProvider.overrideWithValue(WeekShape.monday),
    homeKitchenProvider.overrideWith(
      (ref) => Stream.value(
        const HomeKitchen(ovens: [HomeOven(sheets: 2)], medium: 5),
      ),
    ),
  ];
}

Future<void> _pump(
  WidgetTester tester,
  Size window, {
  List<Override>? overrides,
}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpAnsiApp(
    const FeastTimelineView(feastId: 'f-1'),
    overrides: overrides ?? _overrides(),
  );
  await tester.pump();
  await tester.pump();
}

/// Unmounts the page, so its clocks stop before the test ends.
Future<void> _done(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

Finder _key(String k) => find.byKey(ValueKey(k));

/// How many widgets carry a string key starting [prefix].
int keyedLanes(String prefix) => find
    .byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith(prefix),
        _ => false,
      },
    )
    .evaluate()
    .length;

/// How many of [finder]'s texts are laid out: a block shows its words or
/// its dish's letter, whichever its width allows, and words too wide to wrap
/// show as one line; what is not shown is never laid out. Each text counts
/// once, however many of its widgets the finder meets.
int _shown(Finder finder) => {
  for (final e in finder.evaluate())
    if (e.renderObject case final RenderBox r when r.hasSize) r,
}.length;

/// [text] in either of its forms: wrapping, or on one line.
Finder _words(String text) => find.text(text, findRichText: true);

/// Fails when any text under [within] breaks a word across two lines: two
/// letters side by side drawn on different lines.
void expectNoBrokenWord(WidgetTester tester, Finder within) {
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    find.descendant(of: within, matching: find.byType(RichText)),
  );
  for (final p in paragraphs) {
    // A form the width did not allow is never laid out, so never shown.
    if (!p.hasSize) continue;
    final text = p.text.toPlainText();
    List<TextBox> box(int i) => p.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    for (var i = 0; i + 1 < text.length; i++) {
      final a = text[i];
      final b = text[i + 1];
      if (a.trim().isEmpty || b.trim().isEmpty || a == '-') continue;
      final here = box(i);
      final next = box(i + 1);
      if (here.isEmpty || next.isEmpty) continue;
      expect(
        (here.first.top - next.first.top).abs(),
        lessThan(1),
        reason: '"$text" breaks after "${text.substring(0, i + 1)}"',
      );
    }
  }
}

void main() {
  group('on a tablet (frame A)', () {
    testWidgets('fills the screen: the feast and its Timers on the left, a '
        'lane per oven place and ring, then per dish, on the right', (
      tester,
    ) async {
      await _pump(tester, _tablet);
      expect(
        AnsiLayout.of(tester.element(_key('feast-timeline'))),
        AnsiLayout.expanded,
      );
      expect(tester.takeException(), isNull);

      expect(_key('feast-timeline-back'), findsOneWidget);
      expect(find.text('Week'), findsOneWidget);
      expect(find.text('FRIDAY 25 DEC · DINNER'), findsOneWidget);
      expect(find.text('Christmas dinner'), findsOneWidget);
      expect(
        find.text('5 dishes · 2 cooks · eat at 14:00', findRichText: true),
        findsOneWidget,
      );

      // The heads, in the cook's words, then each dish's letter and name.
      expect(find.text('OVEN'), findsOneWidget);
      expect(find.text('2 shelves, 2 sheets each'), findsOneWidget);
      expect(find.text('HOB'), findsOneWidget);
      expect(find.text('rings 1 · 2'), findsOneWidget);
      for (final (id, letter, title) in [
        ('nut', 'N', 'Nut Roast'),
        ('york', 'Y', 'Yorkshire Puddings'),
        ('stuff', 'S', 'Sage & Onion Stuffing'),
        ('gravy', 'E', 'Easy Vegan Gravy'),
      ]) {
        final head = _key('feast-head-dish-$id');
        expect(
          find.descendant(of: head, matching: find.text(letter)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: head, matching: find.text(title)),
          findsOneWidget,
        );
      }
      // Nobody is named: no cook's head, face or lane.
      expect(find.text('ADA'), findsNothing);
      expect(find.text('MUM'), findsNothing);
      expect(keyedLanes('feast-lane-cook-'), 0);

      for (final place in [1, 2, 3, 4]) {
        expect(_key('feast-lane-oven-oven-$place'), findsOneWidget);
      }
      // Hands-on jobs in their dish's lane, solid; a hands-on job at the hob
      // shows in the ring's lane too.
      expect(
        find.descendant(
          of: _key('feast-lane-dish-nut'),
          matching: _key('feast-task-n1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key('feast-lane-dish-stuff'),
          matching: _key('feast-task-s1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key('feast-lane-ring-2'),
          matching: _key('feast-station-s1'),
        ),
        findsOneWidget,
      );
      // Free time is the kitchen's, when no dish needs hands: one band
      // across every dish's lane.
      expect(find.text('15 min free'), findsOneWidget);
      expect(find.text('7 min'), findsOneWidget);
      final band = tester.getRect(_key('feast-free-${13 * 60}'));
      expect(
        band.left,
        lessThan(tester.getRect(_key('feast-lane-dish-nut')).left + 4),
      );
      expect(
        band.right,
        greaterThan(tester.getRect(_key('feast-lane-dish-gravy')).right - 4),
      );
      expect(find.text('12:25 · oven on, 200°C'), findsOneWidget);
      expect(find.text('On the table · 14:00'), findsOneWidget);
      // Now, on the feast's day.
      expect(find.text('13:23'), findsOneWidget);

      // The Timers: three running, and the rest to come.
      expect(find.text('TIMERS · 3'), findsOneWidget);
      expect(_key('feast-timer-y2'), findsOneWidget);
      // Time left is a span, never a clock time beside the clock times.
      expect(find.text('4 min'), findsOneWidget, reason: 'tins till 13:27');
      expect(find.text('4:00'), findsNothing);
      expect(find.text('till 13:27'), findsOneWidget);
      expect(
        find.descendant(
          of: _key('feast-timer-n3'),
          matching: find.byIcon(FLucideIcons.hourglass),
        ),
        findsOneWidget,
        reason: 'a rest has no station: an hourglass, and no lane',
      );
      expect(_key('feast-station-n3'), findsNothing);

      // A running timer fills up to now: the tins, 13:20 to 13:27, are
      // three minutes of seven in at 13:23.
      final tins = find.descendant(
        of: _key('feast-timer-y2'),
        matching: _key('feast-timer-track'),
      );
      final fill = find.descendant(
        of: _key('feast-timer-y2'),
        matching: find.descendant(
          of: _key('feast-timer-fill'),
          matching: find.byType(ColoredBox),
        ),
      );
      final track = tester.getSize(tins);
      expect(tester.getSize(fill).height, track.height);
      expect(tester.getSize(fill).width, closeTo(track.width * 3 / 7, 0.5));
      await _done(tester);
    });

    testWidgets('a lane only for what the plan uses', (tester) async {
      await _pump(tester, _tablet);
      expect(_key('feast-lane-ring-1'), findsOneWidget);
      expect(_key('feast-lane-ring-2'), findsOneWidget);
      for (final ring in [3, 4, 5]) {
        expect(_key('feast-lane-ring-$ring'), findsNothing);
      }
      // The roasties only cook: no hands, so no lane of their own.
      for (final dish in ['nut', 'york', 'stuff', 'gravy']) {
        expect(_key('feast-lane-dish-$dish'), findsOneWidget);
      }
      expect(_key('feast-lane-dish-roast'), findsNothing);
      expect(_key('feast-head-dish-roast'), findsNothing);
      await _done(tester);
    });

    testWidgets('the side column keys each dish: its colour, its letter '
        'and its name', (tester) async {
      await _pump(tester, _tablet);
      expect(find.text('DISHES'), findsOneWidget);
      for (final (id, letter, title) in [
        ('nut', 'N', 'Nut Roast'),
        ('york', 'Y', 'Yorkshire Puddings'),
        ('stuff', 'S', 'Sage & Onion Stuffing'),
        ('roast', 'R', 'Roasties'),
        ('gravy', 'E', 'Easy Vegan Gravy'),
      ]) {
        final row = _key('feast-key-$id');
        expect(row, findsOneWidget);
        expect(
          find.descendant(of: row, matching: find.text(letter)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.text(title)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.byType(FeastDishSwatch)),
          findsOneWidget,
        );
      }
      await _done(tester);
    });

    testWidgets('an oven with one place reads in full: its head, and the '
        'pill at its change over every lane', (tester) async {
      // Only the nut roast in the oven: one narrow place beside the hob and
      // the dishes.
      final tasks = [
        for (final t in _tasks())
          if ((t['station'] as Map<String, Object?>?)?['shelf'] case null || 1)
            t,
      ];
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(record: _record(tasks: tasks)),
      );
      expect(tester.takeException(), isNull);
      expect(keyedLanes('feast-lane-oven-'), 1);
      final pill = find.text('12:47 · oven on, 200°C');
      expect(pill, findsOneWidget);
      // Painted over the lanes, not inside one of them.
      expect(
        find.ancestor(of: pill, matching: _key('feast-lane-oven-oven-1')),
        findsNothing,
      );
      expect(
        find.ancestor(of: pill, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      // And clear of the next lane, the hob's.
      expect(
        tester.getRect(pill).right,
        lessThanOrEqualTo(tester.getRect(_key('feast-lane-ring-1')).left),
      );
      final note = tester.renderObject<RenderParagraph>(
        find.text('2 shelves, 2 sheets each'),
      );
      expect(note.didExceedMaxLines, isFalse);
      await _done(tester);
    });

    testWidgets('a plan kept with its clashes shows them in amber', (
      tester,
    ) async {
      const said =
          'At 13:29 the nut roast wants 180° and the Yorkshires 220°. '
          'The oven can’t do both.';
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(
            clashes: [
              {
                'rule': 'ovenTemp',
                'message': said,
                'tasks': ['n2', 'y3'],
              },
            ],
          ),
        ),
      );
      expect(find.text(said), findsOneWidget);
      expect(_key('feast-clash-n2'), findsOneWidget);
      expect(_key('feast-clash-y3'), findsOneWidget);
      expect(_key('feast-clash-n1'), findsNothing);
      await _done(tester);
    });

    testWidgets('a plan that passed shows no clash', (tester) async {
      await _pump(tester, _tablet);
      expect(_key('feast-timeline-clashes'), findsNothing);
      expect(find.byKey(const ValueKey('feast-clash-n2')), findsNothing);
      await _done(tester);
    });

    testWidgets('on another day nothing runs, fades or fills', (tester) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(now: DateTime(2026, 12, 20, 9)),
      );
      expect(find.text('TIMERS'), findsOneWidget);
      expect(find.textContaining('till '), findsNothing);
      final faded = tester
          .widgetList<Opacity>(
            find.descendant(
              of: _key('feast-timeline'),
              matching: find.byType(Opacity),
            ),
          )
          .where((o) => o.opacity < 1);
      expect(faded, isEmpty);
      await _done(tester);
    });
  });

  group('words on the lanes', () {
    testWidgets("a hob ring's lane carries the dish's letter, not its "
        'words', (tester) async {
      await _pump(tester, _tablet);
      final ring2 = _key('feast-lane-ring-2');
      expect(
        _shown(find.descendant(of: ring2, matching: _words('Fry the onion'))),
        0,
      );
      expect(
        find.descendant(
          of: ring2,
          matching: find.descendant(
            of: _key('feast-letter-badge'),
            matching: find.text('S'),
          ),
        ),
        findsOneWidget,
      );
      // The words read in full in the dish's lane.
      expect(
        _shown(
          find.descendant(
            of: _key('feast-lane-dish-stuff'),
            matching: _words('Fry the onion'),
          ),
        ),
        1,
      );
      expect(
        _shown(
          find.descendant(
            of: _key('feast-lane-ring-1'),
            matching: _words('Gravy thickens'),
          ),
        ),
        0,
      );
      // At five dishes the oven's places narrow to a letter too, their
      // words in the Timers.
      expect(
        _shown(
          find.descendant(
            of: _key('feast-lane-oven-oven-1'),
            matching: _words('Nut roast'),
          ),
        ),
        0,
      );
      expect(
        _shown(
          find.descendant(
            of: _key('feast-lane-oven-oven-1'),
            matching: find.descendant(
              of: _key('feast-letter-badge'),
              matching: find.text('N'),
            ),
          ),
        ),
        1,
      );
      await _done(tester);
    });

    Future<void> pumpDishes(WidgetTester tester, int dishes) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(
            setup: _setup(dishes: dishes),
            tasks: [
              ..._tasks(),
              for (var i = 6; i <= dishes; i++)
                _task('x$i', 'd$i', 'Job $i', '12:00', 10, hands: true),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }

    Finder rollWords() => find.descendant(
      of: _key('feast-lane-dish-stuff'),
      matching: _words('Roll 18 stuffing balls'),
    );

    testWidgets('a dish lane keeps its words at five dishes', (tester) async {
      await pumpDishes(tester, 5);
      expect(_shown(rollWords()), 1);
      // A tall job has its start under its words.
      expect(
        _shown(
          find.descendant(
            of: _key('feast-task-s2'),
            matching: find.text('12:48'),
          ),
        ),
        1,
      );
      await _done(tester);
    });

    testWidgets('from about eight dishes a lane shows the letter only', (
      tester,
    ) async {
      await pumpDishes(tester, 8);
      expect(_shown(rollWords()), 0);
      expect(
        _shown(
          find.descendant(of: _key('feast-task-s2'), matching: find.text('S')),
        ),
        1,
      );
      await _done(tester);
    });

    testWidgets('two jobs of one dish at once sit side by side in its lane', (
      tester,
    ) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(
            tasks: [
              ..._tasks(),
              _task('n5', 'nut', 'Grease the tin', '12:35', 4, hands: true),
            ],
          ),
        ),
      );
      final lane = tester.getRect(_key('feast-lane-dish-nut'));
      final mix = tester.getRect(_key('feast-task-n1'));
      final tin = tester.getRect(_key('feast-task-n5'));
      expect(mix.width, lessThan(lane.width / 2));
      expect(tin.left, greaterThan(mix.right));
      expect(tin.right, lessThanOrEqualTo(lane.right));
      await _done(tester);
    });

    for (final (name, window) in [('tablet', _tablet), ('phone', _phone)]) {
      testWidgets('no word is broken across two lines on a $name', (
        tester,
      ) async {
        // A word longer than an oven place is wide.
        final tasks = [
          for (final t in _tasks())
            if (t['id'] == 'y3')
              {...t, 'label': 'Supercalifragilistic Yorkshires'}
            else if (t['id'] == 'y1')
              {...t, 'label': 'Whisk the unbelievablyextraordinary batter'}
            else
              t,
        ];
        await _pump(
          tester,
          window,
          overrides: _overrides(record: _record(tasks: tasks)),
        );
        expect(tester.takeException(), isNull);
        expectNoBrokenWord(tester, _key('feast-timeline'));
        await _done(tester);
      });
    }

    testWidgets('the now line runs under the blocks, and its pill hides the '
        'tick it would cover', (tester) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(now: DateTime(2026, 12, 25, 13, 42)),
      );
      expect(find.text('13:42'), findsOneWidget);
      expect(_key('feast-tick-13:40'), findsNothing);
      expect(_key('feast-tick-13:30'), findsOneWidget);
      expect(_key('feast-tick-13:50'), findsOneWidget);
      // In every lane the line is drawn before, so under, the blocks.
      final lane = tester.widget<Stack>(
        find
            .descendant(
              of: _key('feast-lane-ring-2'),
              matching: find.byType(Stack),
            )
            .first,
      );
      final keys = [
        for (final c in lane.children)
          c.key ?? (c is Positioned ? c.child.key : null),
      ];
      // The lane's ground first, then the line, then every block.
      expect(keys.indexOf(const ValueKey('feast-now-under')), 1);
      expect(lane.children.length, greaterThan(2));
      await _done(tester);
    });

    testWidgets('away from a tick the pill hides none', (tester) async {
      await _pump(tester, _tablet);
      expect(find.text('13:23'), findsOneWidget);
      expect(_key('feast-tick-13:20'), findsOneWidget);
      await _done(tester);
    });
  });

  group('on a phone (frame C)', () {
    testWidgets('every job in one column, the same for everyone, with the '
        "kitchen's timers beside it", (tester) async {
      await _pump(tester, _phone);
      expect(tester.takeException(), isNull);
      expect(
        AnsiLayout.of(tester.element(_key('feast-timeline'))),
        AnsiLayout.compact,
      );
      expect(find.text('Christmas dinner'), findsOneWidget);
      expect(find.text('14:00'), findsWidgets, reason: 'the serving pill');
      expect(find.text('COMING UP'), findsOneWidget);

      // The whole plan, whoever is signed in: no one's lane, no switch.
      final column = _key('feast-lane-hands');
      for (final id in ['n1', 'n4', 's1', 's2', 'y1', 'y4', 'g1']) {
        expect(
          find.descendant(of: column, matching: _key('feast-task-$id')),
          findsOneWidget,
          reason: id,
        );
      }
      expect(find.byType(AnsiChip), findsNothing);
      expect(keyedLanes('feast-cook-'), 0);
      // A thin bar per dish with something cooking, lettered at its head.
      for (final dish in ['nut', 'york', 'stuff', 'roast', 'gravy']) {
        expect(_key('feast-rail-$dish'), findsOneWidget);
      }
      expect(_shown(find.text('N')), 1);
      expect(_shown(find.text('E')), 1, reason: 'Easy Vegan Gravy');
      // The foot: the next timer to go off, and how many more run.
      expect(_key('feast-timeline-foot'), findsOneWidget);
      expect(
        find.textContaining('Tins heating', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('+2'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('the same for someone not cooking', (tester) async {
      await _pump(tester, _phone, overrides: _overrides(me: 'm-jun'));
      expect(_key('feast-task-n1'), findsOneWidget);
      expect(_key('feast-task-s2'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('jobs at the same time sit side by side, half as wide, '
        'their words cut short', (tester) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(
          record: _record(
            tasks: [
              for (final t in _tasks())
                if (t['id'] == 'g1') {...t, 'start': '13:27'} else t,
            ],
          ),
        ),
      );
      final column = tester.getRect(_key('feast-lane-hands'));
      final pour = tester.getRect(_key('feast-task-y4'));
      final whisk = tester.getRect(_key('feast-task-g1'));
      expect(pour.width, lessThan(column.width / 2));
      expect(whisk.left, greaterThan(pour.right));
      // A lone job says its start beside its words; two at once leave it
      // out for the words' room.
      expect(
        find.descendant(
          of: _key('feast-task-y4'),
          matching: find.text('13:27'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: _key('feast-task-n1'),
          matching: find.text('12:33'),
        ),
        findsOneWidget,
      );
      await _done(tester);
    });

    testWidgets('the foot opens the Timers', (tester) async {
      await _pump(tester, _phone);
      await tester.tap(_key('feast-timeline-foot'));
      await tester.pumpAndSettle();
      expect(find.text('Timers'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(_key('feast-timer-n2'), findsOneWidget);
      // The phone has no side column: the Timers name each dish's colour.
      expect(find.text('DISHES'), findsOneWidget);
      expect(_key('feast-key-gravy'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('before the day the foot says when the first pan goes on', (
      tester,
    ) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(now: DateTime(2026, 12, 24, 18)),
      );
      expect(
        find.text('Nothing cooking yet. First pan on at 12:20.'),
        findsOneWidget,
      );
      expect(find.text('12:20 · first pan on'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('a plan kept with its clashes shows them in amber', (
      tester,
    ) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(
          record: _record(
            clashes: [
              {
                'rule': 'tooManyHands',
                'message': 'Two jobs need hands at 13:27.',
                'tasks': ['y4'],
              },
            ],
          ),
        ),
      );
      expect(find.text('Two jobs need hands at 13:27.'), findsOneWidget);
      expect(_key('feast-clash-y4'), findsOneWidget);
      await _done(tester);
    });

    testWidgets('more than one clash is a count; See them opens every '
        'sentence in full, its quotes curled', (tester) async {
      const first =
          '"Finish the batter" and "Pour the batter" both need hands at '
          '13:27, but there is 1 cook.';
      const second =
          'At 13:29 the nut roast wants 180° and the Yorkshires 220°, '
          'and the oven can only be one of them for the twenty minutes the '
          'Yorkshires need, so one of the two cooks off what it says.';
      await _pump(
        tester,
        _phone,
        overrides: _overrides(
          record: _record(
            clashes: [
              {
                'rule': 'tooManyHands',
                'message': first,
                'tasks': ['y4'],
              },
              {
                'rule': 'ovenTemp',
                'message': second,
                'tasks': ['n2', 'y3'],
              },
            ],
          ),
        ),
      );
      expect(_key('feast-timeline-clash-count'), findsOneWidget);
      expect(find.text('2 things still clash in this plan.'), findsOneWidget);
      expect(find.text(second), findsNothing);
      await tester.tap(find.text('See them'));
      await tester.pumpAndSettle();
      expect(find.text('What still clashes'), findsOneWidget);
      expect(
        find.text(
          '“Finish the batter” and “Pour the batter” both need hands at '
          '13:27, but there is 1 cook.',
        ),
        findsOneWidget,
      );
      expect(find.text(first), findsNothing, reason: 'shown curled');
      final whole = tester.renderObject<RenderParagraph>(find.text(second));
      expect(whole.didExceedMaxLines, isFalse);
      await _done(tester);
    });
  });

  group('out of date', () {
    for (final (name, size) in [('tablet', _tablet), ('phone', _phone)]) {
      testWidgets('on a $name, a feast changed elsewhere offers plan again, '
          'which plans again', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          routedHost(
            initial: '/feasts/f-1',
            overrides: _overrides(standing: FeastStanding.changedElsewhere),
            routes: {
              '/feasts/f-1': (context, state) =>
                  const FeastTimelineView(feastId: 'f-1'),
              '/feasts/f-1/planning': (context, state) =>
                  const Text('planning'),
            },
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text('plan again'), findsOneWidget);

        await tester.tap(_key('feast-timeline-plan-again'));
        await tester.pumpAndSettle();
        expect(find.text('planning'), findsOneWidget);
        await _done(tester);
      });
    }

    testWidgets('a plan made from what the feast is now has no mark', (
      tester,
    ) async {
      await _pump(tester, _tablet);
      expect(find.text('plan again'), findsNothing);
      await _done(tester);
    });

    testWidgets('a feast on a day gone by only opens', (tester) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(
          standing: FeastStanding.changedElsewhere,
          now: DateTime(2026, 12, 27, 10),
        ),
      );
      expect(find.text('plan again'), findsNothing);
      await _done(tester);
    });
  });

  group('a long plan', () {
    /// Sixty tasks over seven dishes, three hands-on columns, two oven places
    /// and three rings, every label too long for its block, most of them
    /// short.
    List<Map<String, Object?>> long() {
      final dishes = ['nut', 'york', 'stuff', 'roast', 'gravy', 'd6', 'd7'];
      final cooks = ['a', 'b', 'c'];
      final rnd = math.Random(7);
      final at = <String, int>{};
      return [
        for (var i = 0; i < 60; i++)
          () {
            final hands = i.isEven;
            final lane = hands
                ? cooks[i % 3]
                : (i % 5 < 2 ? 'oven${i % 5 + 1}' : 'ring${i % 3 + 1}');
            final start = at[lane] ?? 9 * 60;
            final minutes = 1 + rnd.nextInt(hands ? 4 : 30);
            at[lane] = start + minutes + rnd.nextInt(6);
            String clock(int m) =>
                '${(m ~/ 60).toString().padLeft(2, '0')}:'
                '${(m % 60).toString().padLeft(2, '0')}';
            return _task(
              't$i',
              dishes[i % dishes.length],
              'Peel, top and tail the parsnips and cut them into long '
                  'even batons for roasting, step $i',
              clock(start),
              minutes,
              hands: hands,
              station: hands
                  ? null
                  : lane.startsWith('oven')
                  ? _oven(int.parse(lane.substring(4)))
                  : {'hob': int.parse(lane.substring(4))},
              timer: !hands && i % 3 == 0,
            );
          }(),
      ];
    }

    for (final (name, size) in [('tablet', _tablet), ('phone', _phone)]) {
      testWidgets('draws on a $name without overflowing, and scrolls', (
        tester,
      ) async {
        await _pump(
          tester,
          size,
          overrides: _overrides(
            record: _record(tasks: long(), setup: _setup(dishes: 7)),
            now: DateTime(2026, 12, 25, 10, 30),
          ),
        );
        expect(tester.takeException(), isNull);
        final scroll = _key('feast-timeline-scroll');
        await tester.drag(scroll, const Offset(0, -2000));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.drag(scroll, const Offset(0, 4000));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await _done(tester);
      });
    }

    testWidgets('every task is drawn once in its lane on the tablet', (
      tester,
    ) async {
      final tasks = long();
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(tasks: tasks, setup: _setup(dishes: 7)),
        ),
      );
      for (final t in tasks) {
        final hands = t['kind'] == 'hands';
        expect(
          _key('feast-${hands ? 'task' : 'station'}-${t['id']}'),
          findsOneWidget,
          reason: '${t['id']}',
        );
      }
      await _done(tester);
    });
  });

  group('dish colours', () {
    testWidgets('each dish takes its hue in dish order, the sixth striped', (
      tester,
    ) async {
      final tasks = [
        ..._tasks(),
        _task('six', 'd6', 'Sixth dish job', '12:00', 10, hands: true),
        _task('seven', 'd7', 'Seventh dish job', '12:10', 10, hands: true),
      ];
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(tasks: tasks, setup: _setup(dishes: 7)),
        ),
      );
      Color fillOf(String id) =>
          (tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: _key('feast-task-$id'),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
      FeastDishPattern patternOf(String id) => tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: _key('feast-task-$id'),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((p) => p.painter)
          .whereType<FeastPatternPainter>()
          .single
          .pattern;

      expect(fillOf('n1'), kFeastHues[0].solid, reason: 'nut roast, dish 1');
      expect(fillOf('y4'), kFeastHues[1].solid, reason: 'Yorkshires, dish 2');
      expect(fillOf('s2'), kFeastHues[2].solid, reason: 'stuffing, dish 3');
      expect(fillOf('g1'), kFeastHues[4].solid, reason: 'gravy, dish 5');
      expect(patternOf('n1'), FeastDishPattern.solid);
      expect(fillOf('six'), kFeastHues[0].solid, reason: 'dish 6, hue 1');
      expect(patternOf('six'), FeastDishPattern.striped);
      expect(fillOf('seven'), kFeastHues[1].solid);
      expect(patternOf('seven'), FeastDishPattern.striped);
      // A patterned job's words sit on a plate of the solid, never on the
      // stripes; a plain one's need none.
      Iterable<Color?> platesOf(String id) => tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: _key('feast-task-$id'),
              matching: _key('feast-word-plate'),
            ),
          )
          .map((b) => (b.decoration as BoxDecoration).color);
      // Its words, its start, and the letter it shows when narrow.
      expect(platesOf('six'), [
        kFeastHues[0].solid,
        kFeastHues[0].solid,
        kFeastHues[0].solid,
      ]);
      expect(platesOf('n1'), isEmpty);
      await _done(tester);
    });

    test('the five hues are the Okabe–Ito picks the board signed off', () {
      expect(
        [for (final h in kFeastHues) h.solid],
        const [
          Color(0xFF0072B2),
          Color(0xFFC25400),
          Color(0xFF7FD1B9),
          Color(0xFFF0E442),
          Color(0xFF3A3A3A),
        ],
      );
      expect(kFeastHues, hasLength(kFeastDishHues));
    });

    test('three dark hues with white words, two light with dark: lightness '
        'separates them as well as hue', () {
      final light = [
        for (final h in kFeastHues) h.solid.computeLuminance() > 0.3,
      ];
      expect(light, [false, false, true, true, false]);
      for (final (i, h) in kFeastHues.indexed) {
        expect(
          h.onSolid,
          light[i] ? const Color(0xFF18211C) : const Color(0xFFFFFFFF),
        );
      }
    });

    test('every word on a dish reads at 4.5 to 1 or better, the patterned '
        'dishes too', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
      }

      // Dishes 1 to 15: the five hues plain, striped and dotted.
      for (var i = 0; i < 3 * kFeastDishHues; i++) {
        final look = feastDishLook(i);
        final h = feastHueOf(look);
        final patterned = look.pattern != FeastDishPattern.solid;
        // A hands-on job's name and start: on the solid, or on a plate of
        // it over the pattern.
        expect(
          contrast(h.solid, h.onSolid),
          greaterThanOrEqualTo(4.5),
          reason: 'dish ${i + 1} on its solid',
        );
        // A bar's name and end: on the tint, on the part that has run, and
        // on the pattern over either.
        final grounds = {
          'tint': h.tint,
          'running': h.running,
          if (patterned) ...{
            'pattern': Color.alphaBlend(h.patternOnTint, h.tint),
            'pattern, running': Color.alphaBlend(h.patternOnTint, h.running),
          },
        };
        for (final MapEntry(:key, :value) in grounds.entries) {
          expect(
            contrast(value, h.onTint),
            greaterThanOrEqualTo(4.5),
            reason: 'dish ${i + 1} on its $key',
          );
        }
        // A rail's letter, and the key's, on the page.
        expect(
          contrast(AnsiColors.paper, h.onTint),
          greaterThanOrEqualTo(4.5),
          reason: 'dish ${i + 1} on the page',
        );
      }
    });
  });
}
