/// The plan's timeline: frame A on a tablet with a lane per dish and only
/// dishes (what sits over what, where each thing is, the oven's strip and
/// pills, the free time's words), frame C on a phone with the whole plan in
/// one column, narrow lanes, a plan kept with its clashes, one the feast has
/// moved on from, a long plan, the dish palette, and the words read at the
/// tablet's real widths in the app's real fonts. Nobody is named anywhere.
library;

import 'dart:math' as math;

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/theme/ansi_tokens.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_timeline.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_dish_palette.dart';
import 'package:ansi/features/feast/presentation/feast_timeline_lanes.dart';
import 'package:ansi/features/feast/presentation/feast_timeline_view.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/push/data/push_providers.dart';
import 'package:ansi/features/push/domain/push.dart';
import 'package:ansi/features/push/presentation/push_runner.dart';
import 'package:ansi/features/timers/data/timer_providers.dart';
import 'package:ansi/features/timers/domain/cook_timer.dart';
import 'package:ansi/shared/ansi_chip.dart';
import 'package:ansi/shared/ansi_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
// Riverpod 3 keeps `Override` in the misc barrel.
import 'package:hooks_riverpod/hooks_riverpod.dart' show ProviderScope;
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/fake_timer_platform.dart';
import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';

const _tablet = Size(1180, 820);

/// A tablet held upright: 1032 wide, beside the 300 side column.
const _portrait = Size(1032, 1376);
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
  DateTime? today,
  String? me = 'm-ada',
  FeastLive? live,
  FakeTimerPlatform? platform,
  _Writes? feasts,
  HomeKitchen kitchen = const HomeKitchen(
    ovens: [HomeOven(sheets: 2)],
    medium: 5,
  ),
}) {
  final at = now ?? DateTime(2026, 12, 25, 13, 23);
  final kitchenLive = live ?? (at.day == 25 ? _going() : FeastLive.none);
  return [
    feastByIdProvider('f-1').overrideWith((ref) => Stream.value(_feast)),
    feastPlanRecordProvider(
      'f-1',
    ).overrideWith((ref) => Stream.value(record ?? _record())),
    feastStandingProvider('f-1').overrideWith((ref) => standing),
    feastCookedProvider('f-1').overrideWith((ref) => null),
    todayProvider.overrideWithBuild(
      (ref, notifier) => today ?? DateTime(at.year, at.month, at.day),
    ),
    clockProvider.overrideWithValue(() => at),
    currentMemberIdProvider.overrideWithValue(me),
    membersProvider.overrideWith((ref) => Stream.value(_members)),
    weekShapeProvider.overrideWithValue(WeekShape.monday),
    homeKitchenProvider.overrideWith((ref) => Stream.value(kitchen)),
    feastLiveProvider('f-1').overrideWith((ref) => Stream.value(kitchenLive)),
    feastRepositoryProvider.overrideWithValue(
      (feasts ?? _Writes())
        ..record = record ?? _record()
        ..live = kitchenLive,
    ),
    ...timerOverrides(platform: platform ?? FakeTimerPlatform()),
  ];
}

/// What the page and the day's runner read, and the taps the page
/// writes.
class _Writes implements FeastRepository {
  FeastPlanRecord record = _record();
  FeastLive live = FeastLive.none;
  final ticks = <String>[];

  @override
  Stream<Feast?> watchFeast(String feastId) => Stream.value(_feast);

  @override
  Stream<FeastPlanRecord?> watchPlan(String feastId) => Stream.value(record);

  @override
  Stream<FeastLive> watchLive(String feastId) => Stream.value(live);

  @override
  Future<void> tap(
    String feastId,
    FeastTap tap, {
    required DateTime at,
  }) async => ticks.addAll([
    for (final id in tap.starts) '$id:in',
    for (final id in tap.finishes) '$id:true',
  ]);

  @override
  Future<void> untap(String feastId, FeastTap tap) async => ticks.addAll([
    for (final id in {...tap.starts, ...tap.finishes}) '$id:false',
  ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// How often the tablet's switch asked the browser to notify.
var _asked = 0;

/// A browser tablet, signed in and not yet asked for notifications.
class _TabletRunner extends PushRunner {
  @override
  PushHere build() => const PushHere(available: true, form: PushForm.tablet);

  @override
  Future<bool> enable() async {
    _asked++;
    return false;
  }
}

/// Christmas at 13:23, everything that cooks put in at its time.
FeastLive _going({Set<String> ticked = const {}}) => FeastLive(
  starts: {
    'pre': DateTime(2026, 12, 25, 12, 25),
    'r1': DateTime(2026, 12, 25, 12, 40),
    'n2': DateTime(2026, 12, 25, 12, 47),
    'r2': DateTime(2026, 12, 25, 12, 53),
    'y2': DateTime(2026, 12, 25, 13, 20),
  },
  ticks: {
    'r1': DateTime(2026, 12, 25, 12, 53),
    // Each its own tap: what one tap did is taken back together.
    for (final (i, id) in ticked.indexed) id: DateTime(2026, 12, 25, 13, 19, i),
  },
);

/// And every job before it ticked off at its end.
FeastLive _onTime() => _going(ticked: {'s1', 'n1', 's2', 'y1'});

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
  // The page opens on Steps (`feast_steps_test.dart`); these read the lanes.
  await tester.tap(_key('feast-view-timeline'));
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

/// The place among [stack]'s children of the one that is, or holds, the
/// first widget [f] finds: the order they paint in.
int _childHolding(WidgetTester tester, Stack stack, Finder f) {
  final target = f.evaluate().first.widget;
  return stack.children.indexWhere(
    (c) =>
        identical(c, target) ||
        find
            .descendant(of: find.byWidget(c), matching: find.byWidget(target))
            .evaluate()
            .isNotEmpty,
  );
}

/// Christmas's first five dishes, or fewer, then a job each for the rest:
/// the setup and the tasks.
(Map<String, Object?>, List<Map<String, Object?>>) _withDishes(int dishes) {
  final all = _setup(dishes: math.max(dishes, 5));
  final kept = (all['dishes']! as List).take(dishes).toList();
  final ids = {for (final d in kept) (d as Map)['id']};
  return (
    {...all, 'dishes': kept},
    [
      for (final t in _tasks())
        if (ids.contains(t['dish'])) t,
      for (var i = 6; i <= dishes; i++)
        _task('x$i', 'd$i', 'Job $i', '12:00', 10, hands: true),
    ],
  );
}

/// The timeline with [dishes] dishes ([_withDishes]) on [window].
Future<void> _pumpDishes(WidgetTester tester, Size window, int dishes) async {
  final (setup, tasks) = _withDishes(dishes);
  await _pump(
    tester,
    window,
    overrides: _overrides(
      record: _record(setup: setup, tasks: tasks),
    ),
  );
  expect(tester.takeException(), isNull);
}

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

/// Fails unless every block in the lanes shows its words, not its letter,
/// and every task's name is drawn in full: on its own, within its lines; on
/// one line before its place, wholly before the cut. Returns how many names
/// it read.
int _expectWordsRead(WidgetTester tester) {
  final lanes = _key('feast-lanes');
  expect(
    _shown(find.descendant(of: lanes, matching: _key('feast-letter-badge'))),
    0,
    reason: 'no block narrowed to its letter',
  );
  final labels = {for (final t in _tasks()) t['label']! as String};
  var read = 0;
  for (final p in tester.renderObjectList<RenderParagraph>(
    find.descendant(of: lanes, matching: find.byType(RichText)),
  )) {
    if (!p.hasSize) continue;
    final text = p.text.toPlainText();
    if (labels.contains(text)) {
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" is cut');
      read++;
      continue;
    }
    for (final label in labels) {
      if (!text.startsWith('$label · ')) continue;
      final painter = TextPainter(
        text: TextSpan(text: label, style: _styleOf(p.text)),
        textDirection: TextDirection.ltr,
        textScaler: p.textScaler,
        maxLines: 1,
      )..layout();
      expect(
        painter.width,
        lessThanOrEqualTo(p.size.width - 8),
        reason: '"$label" is cut in "$text"',
      );
      painter.dispose();
      read++;
    }
  }
  return read;
}

/// The style [span]'s first words are drawn in.
TextStyle? _styleOf(InlineSpan span) {
  final own = span.style;
  if (span is TextSpan && span.text == null && span.children != null) {
    final inner = _styleOf(span.children!.first);
    return own == null ? inner : own.merge(inner);
  }
  return own;
}

void main() {
  group('on a tablet (frame A)', () {
    testWidgets('fills the screen: the feast and its Timers on the left, a '
        'lane per dish and only dishes on the right', (tester) async {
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

      // The heads: a small oven over its strip, then each dish's letter and
      // name, the roasties too, though they only cook.
      expect(
        find.descendant(
          of: _key('feast-head-oven'),
          matching: find.text('oven'),
        ),
        findsOneWidget,
      );
      expect(find.text('HOB'), findsNothing);
      for (final (id, letter, title) in [
        ('nut', 'N', 'Nut Roast'),
        ('york', 'Y', 'Yorkshire Puddings'),
        ('stuff', 'S', 'Sage & Onion Stuffing'),
        ('roast', 'R', 'Roasties'),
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

      // Everything a dish has sits in its lane: what takes hands, what
      // cooks in the oven or on the hob, and what rests.
      for (final (dish, ids) in [
        ('nut', ['task-n1', 'passive-pre', 'passive-n2', 'passive-n3']),
        ('stuff', ['task-s1', 'task-s2', 'passive-s3']),
        ('roast', ['passive-r1', 'passive-r2']),
        ('gravy', ['task-g1', 'passive-g2']),
      ]) {
        for (final id in ids) {
          expect(
            find.descendant(
              of: _key('feast-lane-dish-$dish'),
              matching: _key('feast-$id'),
            ),
            findsOneWidget,
            reason: '$dish: $id',
          );
        }
      }
      // Free time is the kitchen's, when no dish needs hands: one band
      // behind every lane, its words in the first lane with nothing in it.
      final band = tester.getRect(_key('feast-free-${13 * 60}'));
      expect(
        band.left,
        lessThan(tester.getRect(_key('feast-lane-dish-nut')).left + 4),
      );
      expect(
        band.right,
        greaterThan(tester.getRect(_key('feast-lane-dish-gravy')).right - 4),
      );
      expect(
        find.descendant(
          of: _key('feast-lane-dish-york'),
          matching: find.text('15 min free'),
        ),
        findsOneWidget,
        reason: 'the nut roast is in the oven; the Yorkshires wait',
      );
      expect(
        find.descendant(
          of: _key('feast-lane-dish-gravy'),
          matching: find.text('7 min'),
        ),
        findsOneWidget,
        reason: 'every other dish has something cooking',
      );
      expect(find.text('12:25 · oven on, 200°C'), findsOneWidget);
      expect(find.text('12:20 · first pan on'), findsOneWidget);
      expect(find.text('On the table · 14:00'), findsOneWidget);
      // Now, on the feast's day: the line's pill, and the Now card's.
      expect(find.text('13:23'), findsNWidgets(2));

      // The Timers: the three that are in, under the Now
      // cards.
      expect(_key('feast-now'), findsOneWidget);
      expect(_key('feast-after'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('TIMERS · 3'),
        200,
        scrollable: find.descendant(
          of: _key('feast-timeline-side'),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('TIMERS · 3'), findsOneWidget);
      expect(_key('feast-timer-y2'), findsOneWidget);
      // Time left is a span, never a clock time beside the clock times.
      expect(find.text('4 min'), findsOneWidget, reason: 'tins till 13:27');
      expect(find.text('4:00'), findsNothing);
      expect(find.text('at 13:27'), findsOneWidget);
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

    testWidgets('a lane per dish and only dishes: none for an oven place or '
        'a ring, none for a dish with nothing in the plan', (tester) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(record: _record(setup: _setup(dishes: 6))),
      );
      expect(keyedLanes('feast-lane-oven-'), 0);
      expect(keyedLanes('feast-lane-ring-'), 0);
      expect(keyedLanes('feast-lane-hands'), 0);
      for (final dish in ['nut', 'york', 'stuff', 'roast', 'gravy']) {
        expect(_key('feast-lane-dish-$dish'), findsOneWidget);
        expect(_key('feast-head-dish-$dish'), findsOneWidget);
      }
      expect(_key('feast-lane-dish-d6'), findsNothing);
      expect(_key('feast-head-dish-d6'), findsNothing);
      // Each task drawn once.
      for (final t in _tasks()) {
        final kind = t['kind'] == 'hands' ? 'task' : 'passive';
        expect(_key('feast-$kind-${t['id']}'), findsOneWidget);
      }
      await _done(tester);
    });

    testWidgets("each block says where it is in the kitchen's words; a rest "
        "says no place, and no block says the oven's figure", (tester) async {
      await _pump(tester, _tablet);
      // Two sheets to a shelf: places 1 and 2 are the top shelf.
      Finder said(String id, String text) => find.descendant(
        of: _key('feast-$id'),
        matching: find.textContaining(text, findRichText: true),
      );
      expect(_shown(said('passive-n2', 'Oven · top shelf')), 1);
      expect(_shown(said('passive-r2', 'Oven · top shelf')), 1);
      expect(_shown(said('passive-s3', 'Oven · bottom shelf')), 1);
      expect(_shown(said('passive-g2', 'Hob · ring 1')), 1);
      expect(_shown(said('task-s1', 'Hob · ring 2')), 1);
      expect(_shown(said('passive-n3', 'Nut roast rests')), 1);
      expect(_shown(said('passive-n3', '·')), 0, reason: 'a rest: no place');
      expect(_shown(said('task-n1', 'Oven')), 0, reason: 'no station');
      expect(
        find.descendant(
          of: _key('feast-lanes'),
          matching: find.textContaining('200°C', findRichText: true),
        ),
        findsOneWidget,
        reason: 'the strip, and no block',
      );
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

    testWidgets('the side column offers Ring on this tablet under Also '
        'ringing on, asking the browser from the tap', (tester) async {
      _asked = 0;
      await _pump(
        tester,
        _tablet,
        overrides: [
          ..._overrides(),
          pushRunnerProvider.overrideWith(_TabletRunner.new),
          pushDevicesProvider.overrideWith(
            (ref) => Stream.value(const [
              PushDeviceRow(
                id: 'ada-phone',
                memberId: 'ada',
                memberName: 'Ada',
                form: PushForm.phone,
                rings: true,
              ),
            ]),
          ),
        ],
      );
      await tester.pump();
      // The foot of the side column, past the dish key and the timers.
      await tester.scrollUntilVisible(
        _key('ring-here'),
        200,
        scrollable: find
            .ancestor(
              of: find.text('DISHES'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      final also = find.textContaining('Also ringing on Ada’s phone');
      final ring = find.text('Ring on this tablet');
      expect(also, findsOneWidget);
      expect(ring, findsOneWidget);
      expect(
        tester.getTopLeft(ring).dy,
        greaterThan(tester.getTopLeft(also).dy),
      );
      await tester.tap(
        find.descendant(of: _key('ring-here'), matching: find.byType(FSwitch)),
      );
      await tester.pump();
      expect(_asked, 1);
      await _done(tester);
    });

    testWidgets('the oven has no lane: its figure is a strip beside the '
        'clock, and each change a dashed line across every lane with its '
        'pill over them', (tester) async {
      await _pump(tester, _tablet);
      final strip = tester.getRect(_key('feast-strip-oven-${12 * 60 + 25}'));
      final nut = tester.getRect(_key('feast-lane-dish-nut'));
      final gravy = tester.getRect(_key('feast-lane-dish-gravy'));
      final tick = tester.getRect(_key('feast-tick-12:30'));
      expect(strip.left, greaterThanOrEqualTo(tick.right));
      expect(strip.right, lessThanOrEqualTo(nut.left));
      expect(strip.width, 14);
      expect(
        find.descendant(
          of: _key('feast-strip-oven-${12 * 60 + 25}'),
          matching: find.text('200°C'),
        ),
        findsOneWidget,
      );
      final line = tester.getRect(_key('feast-heat-line-${12 * 60 + 25}'));
      expect(line.left, lessThanOrEqualTo(strip.left));
      expect(line.right, greaterThanOrEqualTo(gravy.right));
      final firstPan = tester.getRect(_key('feast-heat-line-${12 * 60 + 20}'));
      expect(firstPan.right, greaterThanOrEqualTo(gravy.right));

      final pill = _key('feast-oven-pill-oven-${12 * 60 + 25}');
      // Painted over the lanes, not inside one of them, and just above its
      // line, from the first lane.
      expect(
        find.ancestor(of: pill, matching: _key('feast-lane-dish-nut')),
        findsNothing,
      );
      expect(
        find.ancestor(of: pill, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      expect(tester.getRect(pill).bottom, lessThanOrEqualTo(line.top + 1));
      expect(tester.getRect(pill).left, closeTo(nut.left, 3));
      await _done(tester);
    });

    testWidgets('two ovens: a numbered strip each, and their blocks and '
        'pills say which', (tester) async {
      final setup = {
        ..._setup(),
        'kitchen': {
          'ovens': [
            {'id': 'oven-1', 'name': 'oven 1', 'shelves': 4},
            {'id': 'oven-2', 'name': 'oven 2', 'shelves': 2},
          ],
          'hob_rings': 5,
        },
      };
      final tasks = [
        for (final t in _tasks())
          if ((t['station'] as Map<String, Object?>?)?['oven'] != null)
            {
              ...t,
              'station': t['dish'] == 'stuff'
                  ? {'oven': 'oven-2', 'shelf': 2, 'temp_c': 160}
                  : {
                      ...t['station']! as Map<String, Object?>,
                      'oven': 'oven-1',
                    },
            }
          else
            t,
      ];
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(setup: setup, tasks: tasks),
          kitchen: const HomeKitchen(
            ovens: [HomeOven(sheets: 2), HomeOven()],
            medium: 5,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: _key('feast-head-oven'),
          matching: find.text('ovens'),
        ),
        findsOneWidget,
      );
      expect(find.text('1 · 200°C'), findsOneWidget);
      expect(find.text('2 · 160°C'), findsOneWidget);
      expect(
        tester.getRect(_key('feast-strip-oven-2-${13 * 60 + 25}')).left,
        greaterThan(
          tester.getRect(_key('feast-strip-oven-1-${12 * 60 + 25}')).right,
        ),
      );
      expect(find.text('13:25 · oven 2 on, 160°C'), findsOneWidget);
      expect(find.text('12:25 · oven 1 on, 200°C'), findsOneWidget);
      expect(
        _shown(
          find.descendant(
            of: _key('feast-passive-s3'),
            matching: find.textContaining(
              'Oven 2 · bottom shelf',
              findRichText: true,
            ),
          ),
        ),
        1,
      );
      expect(
        _shown(
          find.descendant(
            of: _key('feast-passive-n2'),
            matching: find.textContaining(
              'Oven 1 · top shelf',
              findRichText: true,
            ),
          ),
        ),
        1,
      );
      await _done(tester);
    });

    testWidgets('a job for hands while its dish cooks sits over the right of '
        'the cooking block, edged in white; the block keeps its width and '
        'its words clear', (tester) async {
      await _pump(tester, _tablet);
      // The batter is poured as the Yorkshires go in.
      final lane = tester.getRect(_key('feast-lane-dish-york'));
      final bake = tester.getRect(_key('feast-passive-y3'));
      final pour = tester.getRect(_key('feast-task-y4'));
      final inner = lane.width - 6;
      expect(bake.left, closeTo(lane.left + 3, 0.5));
      expect(bake.width, closeTo(inner, 0.5));
      expect(pour.right, closeTo(bake.right, 0.5));
      expect(pour.width, closeTo(kFeastOverWidth * inner - 1, 0.5));
      expect(pour.top, closeTo(bake.top, 0.5));
      // Two minutes, drawn two lines tall: longer than it lasts, so its
      // words read.
      expect(
        pour.height,
        closeTo(feastOverLeast(FeastTimelineScale.wide), 0.5),
      );
      expect(pour.height, greaterThan(2 * 6.4));
      final edge = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: _key('feast-task-y4'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .expand((d) => d.boxShadow ?? const <BoxShadow>[]);
      expect(edge.single.color, AnsiColors.surface);
      // Drawn over the block: later in the lane.
      final stack = tester.widget<Stack>(_key('feast-lane-dish-york'));
      int at(Finder f) => _childHolding(tester, stack, f);
      expect(
        at(_key('feast-task-y4')),
        greaterThan(at(_key('feast-passive-y3'))),
      );
      // The Yorkshires' words start under the pouring, across the block.
      final words = tester.getRect(
        find
            .descendant(
              of: _key('feast-passive-y3'),
              matching: _words('Yorkshires'),
            )
            .first,
      );
      expect(words.top, greaterThanOrEqualTo(pour.bottom));
      // Apart in time, a job for hands takes the whole lane.
      final whisk = tester.getRect(_key('feast-task-g1'));
      final gravy = tester.getRect(_key('feast-lane-dish-gravy'));
      expect(whisk.width, closeTo(gravy.width - 6, 0.5));
      await _done(tester);
    });

    testWidgets("a stretched job over its dish's cooking moves up rather "
        'than cover the next job or run past the lane', (tester) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(
            tasks: [
              ..._tasks(),
              // The gravy is stirred two minutes before it is done, and
              // poured as soon as it is.
              _task(
                'g3',
                'gravy',
                'Stir in the juices',
                '13:51',
                2,
                hands: true,
              ),
              _task('g4', 'gravy', 'Pour the gravy', '13:53', 3, hands: true),
              // The stuffing keeps warm to the end, garnished at the last.
              _task('s4', 'stuff', 'Keeps warm', '13:55', 5, station: _oven(3)),
              _task(
                's5',
                'stuff',
                'Garnish the stuffing',
                '13:58',
                2,
                hands: true,
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final least = feastOverLeast(FeastTimelineScale.wide);
      final stir = tester.getRect(_key('feast-task-g3'));
      final pour = tester.getRect(_key('feast-task-g4'));
      final simmer = tester.getRect(_key('feast-passive-g2'));
      expect(stir.height, closeTo(least, 0.5));
      expect(stir.bottom, lessThanOrEqualTo(pour.top - 1.5));
      // Moved up from its start, 13:51, eight minutes into the simmer.
      expect(stir.top, lessThan(simmer.top + 8 * 6.4 - 1));
      expect(stir.top, greaterThan(simmer.top), reason: 'still over it');
      final whisk = tester.getRect(_key('feast-task-g1'));
      expect(stir.top, greaterThanOrEqualTo(whisk.bottom));

      final lane = tester.getRect(_key('feast-lane-dish-stuff'));
      final garnish = tester.getRect(_key('feast-task-s5'));
      // The lanes' ground ends at 14:00, 100 minutes below 12:20.
      final end = lane.top + FeastTimelineScale.wide.top + 100 * 6.4;
      expect(garnish.height, closeTo(least, 0.5));
      expect(garnish.bottom, lessThanOrEqualTo(end + 0.5));
      for (final id in ['g3', 's5']) {
        expect(
          _shown(
            find.descendant(
              of: _key('feast-task-$id'),
              matching: _key('feast-letter-badge'),
            ),
          ),
          0,
        );
      }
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
          live: FeastLive.none,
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
    testWidgets('a tall job has its start under its words; a short one says '
        'its words and its place on one line', (tester) async {
      await _pump(tester, _tablet);
      expect(
        _shown(
          find.descendant(
            of: _key('feast-task-s2'),
            matching: _words('Roll 18 stuffing balls'),
          ),
        ),
        1,
      );
      expect(
        _shown(
          find.descendant(
            of: _key('feast-task-s2'),
            matching: find.text('12:48'),
          ),
        ),
        1,
      );
      expect(
        _shown(
          find.descendant(
            of: _key('feast-task-s1'),
            matching: _words('Fry the onion · Hob · ring 2'),
          ),
        ),
        1,
      );
      await _done(tester);
    });

    testWidgets('only a very narrow lane shows the letter alone', (
      tester,
    ) async {
      await _pumpDishes(tester, _tablet, 8);
      final roll = find.descendant(
        of: _key('feast-task-s2'),
        matching: _words('Roll 18 stuffing balls'),
      );
      expect(_shown(roll), 1, reason: 'eight dishes still read');
      await _done(tester);

      await _pumpDishes(tester, _tablet, 12);
      expect(_shown(roll), 0);
      expect(
        _shown(
          find.descendant(of: _key('feast-task-s2'), matching: find.text('S')),
        ),
        1,
      );
      await _done(tester);
    });

    testWidgets('two jobs of one dish at once split its lane in two', (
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
      expect(mix.width, closeTo((lane.width - 6) / 2 - 1, 0.5));
      expect(mix.left, closeTo(lane.left + 3, 0.5));
      expect(tin.left, greaterThan(mix.right));
      expect(tin.right, closeTo(lane.right - 3, 0.5));
      await _done(tester);
    });

    for (final (name, window) in [('tablet', _tablet), ('phone', _phone)]) {
      testWidgets('no word is broken across two lines on a $name', (
        tester,
      ) async {
        // A word wider than its block.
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
      expect(
        find.descendant(
          of: _key('feast-timeline'),
          matching: find.text('13:42'),
        ),
        findsOneWidget,
      );
      expect(_key('feast-tick-13:40'), findsNothing);
      expect(_key('feast-tick-13:30'), findsOneWidget);
      expect(_key('feast-tick-13:50'), findsOneWidget);
      // On every lane's ground, drawn before, so under, the blocks; the
      // lines at a change of heat too.
      final lanes = tester.widget<Stack>(_key('feast-lanes'));
      int at(Finder f) => _childHolding(tester, lanes, f);
      final blocks = at(_key('feast-lane-dish-nut'));
      expect(_key('feast-now-under'), findsNWidgets(5));
      expect(at(_key('feast-now-under').first), lessThan(blocks));
      expect(at(_key('feast-heat-line-${12 * 60 + 25}')), lessThan(blocks));
      expect(at(_key('feast-free-${13 * 60}')), lessThan(blocks));
      await _done(tester);
    });

    testWidgets('away from a tick the pill hides none', (tester) async {
      await _pump(tester, _tablet);
      expect(
        find.descendant(
          of: _key('feast-timeline'),
          matching: find.text('13:23'),
        ),
        findsOneWidget,
      );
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
      // Only the page's own three ways to read the plan.
      expect(find.byType(AnsiChip), findsNWidgets(3));
      expect(keyedLanes('feast-view-'), 3);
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
        find.descendant(
          of: _key('feast-timeline-foot'),
          matching: find.text('Tins heating · at 13:27', findRichText: true),
        ),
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

    testWidgets(
      'the foot opens the Timers, and goes to the step that is next out',
      (tester) async {
        await _pump(tester, _phone);
        await tester.tap(_key('feast-foot-timers'));
        await tester.pumpAndSettle();
        expect(find.text('Timers'), findsOneWidget);
        expect(find.text('Close'), findsOneWidget);
        expect(_key('feast-timer-n2'), findsOneWidget);
        // The phone has no side column: the Timers name each dish's colour.
        expect(find.text('DISHES'), findsOneWidget);
        expect(_key('feast-key-gravy'), findsOneWidget);
        await tester.tap(_key('feast-timer-n2'));
        await tester.pumpAndSettle();
        expect(find.text('Timers'), findsNothing);
        Rect view() => tester.getRect(_key('feast-timeline-scroll'));
        void seen(String step) {
          final row = tester.getRect(_key('feast-step-$step'));
          expect(row.top, greaterThanOrEqualTo(view().top), reason: step);
          expect(row.top, lessThan(view().bottom), reason: step);
        }

        seen('n2-out');
        await tester.tap(_key('feast-timeline-foot'));
        await tester.pumpAndSettle();
        seen('y2-out');
        await _done(tester);
      },
    );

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
          live: FeastLive.none,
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
          live: FeastLive.none,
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

    testWidgets("every task is drawn once in its dish's lane on the tablet", (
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
          find.descendant(
            of: _key('feast-lane-dish-${t['dish']}'),
            matching: _key('feast-${hands ? 'task' : 'passive'}-${t['id']}'),
          ),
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

  // Last, since the real faces stay loaded for whatever runs after.
  group("words read at the tablet's widths, in the real fonts", () {
    setUpAll(loadAnsiFonts);

    for (final (name, window, dishes) in [
      ('five dishes in landscape', _tablet, 5),
      ('four dishes in portrait', _portrait, 4),
    ]) {
      testWidgets('every name reads in full at $name, a job over its '
          "dish's cooking too", (tester) async {
        await _pumpDishes(tester, window, dishes);
        expect(
          AnsiLayout.of(tester.element(_key('feast-timeline'))),
          AnsiLayout.expanded,
        );
        expect(keyedLanes('feast-lane-dish-'), dishes);
        final read = _expectWordsRead(tester);
        expect(read, greaterThan(10), reason: 'the names were found');
        await _done(tester);
      });
    }

    testWidgets('at five dishes in portrait every block still has words; '
        "a job over its dish's cooking may end in …", (tester) async {
      await _pumpDishes(tester, _portrait, 5);
      expect(
        _shown(
          find.descendant(
            of: _key('feast-lanes'),
            matching: _key('feast-letter-badge'),
          ),
        ),
        0,
      );
      expect(
        _shown(
          find.descendant(
            of: _key('feast-task-y4'),
            matching: _words('Pour the batter'),
          ),
        ),
        1,
      );
      await _done(tester);
    });
  });

  group('on the feast’s day', () {
    testWidgets('one Now card for the kitchen, and After that under it on '
        'the tablet', (tester) async {
      await _pump(tester, _tablet, overrides: _overrides(live: _onTime()));
      final now = _key('feast-now');
      Finder inNow(String text) =>
          find.descendant(of: now, matching: find.text(text));
      expect(inNow('NOW'), findsOneWidget);
      expect(inNow('13:23'), findsOneWidget);
      expect(inNow('2 minutes free'), findsOneWidget);
      expect(inNow('THEN, AT 13:25'), findsOneWidget);
      expect(inNow('Stuffing'), findsOneWidget);
      final after = _key('feast-after');
      expect(
        find.descendant(
          of: after,
          matching: find.textContaining('pour the batter'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: after, matching: find.text('13:27')),
        findsOneWidget,
      );
      await _done(tester);
    });

    testWidgets('a job not ticked by its end holds the card, in amber', (
      tester,
    ) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(live: _going(ticked: {'s1', 'n1', 's2'})),
      );
      final now = _key('feast-now');
      expect(
        find.descendant(of: now, matching: find.text('3 minutes over')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: now, matching: find.text('STILL GOING?')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: now, matching: find.text('Finish the batter')),
        findsOneWidget,
      );
      final box = tester.widget<Container>(now).decoration! as BoxDecoration;
      expect(box.color, AnsiColors.cautionInk);
      // The phone has no After that card.
      expect(_key('feast-after'), findsNothing);
      await _done(tester);
    });

    testWidgets('ticked off early: how far ahead, and what is next', (
      tester,
    ) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(
          now: DateTime(2026, 12, 25, 13, 16),
          live: FeastLive(
            starts: _going().starts,
            ticks: {
              ..._going(ticked: {'s1', 'n1', 's2'}).ticks,
              'y1': DateTime(2026, 12, 25, 13, 17),
            },
          ),
        ),
      );
      final now = _key('feast-now');
      expect(
        find.descendant(of: now, matching: find.text('3 minutes ahead')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: now, matching: find.text('NEXT, DUE AT 13:25')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: now,
          matching: find.text('Start it now if you like.'),
        ),
        findsOneWidget,
      );
      await _done(tester);
    });

    testWidgets('a tap ticks a job off; a second undoes it', (tester) async {
      final writes = _Writes();
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(live: _onTime(), feasts: writes),
      );
      await tester.tap(_key('feast-task-g1'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(writes.ticks, ['g1:true']);
      // A ticked job is ruled through and greyed; a tap undoes it.
      expect(_key('feast-ticked-y1'), findsOneWidget);
      expect(
        tester.widget<Opacity>(_key('feast-task-y1')).opacity,
        closeTo(0.45, 0.001),
      );
      final words = tester.widget<Text>(
        find
            .descendant(
              of: _key('feast-task-y1'),
              matching: find.text('Finish the batter'),
            )
            .first,
      );
      expect(words.style?.decoration, TextDecoration.lineThrough);
      await tester.tap(_key('feast-ticked-y1'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(writes.ticks, ['g1:true', 'y1:false']);
      await _done(tester);
    });

    testWidgets('a tap on something cooking opens its steps, with their '
        'buttons', (tester) async {
      final writes = _Writes();
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(live: _onTime(), feasts: writes),
      );
      await tester.tap(_key('feast-passive-n2'));
      await tester.pumpAndSettle();
      expect(writes.ticks, isEmpty);
      expect(_key('feast-block-n2'), findsOneWidget);
      await tester.tap(_key('feast-do-n2-out'));
      await tester.pumpAndSettle();
      expect(writes.ticks, ['n2:true']);
      await _done(tester);
    });

    testWidgets('a plan that moved has its clashes checked again', (
      tester,
    ) async {
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(
          record: _record(
            clashes: [
              {
                'message': 'A clash the nudge has left behind',
                'tasks': ['y4'],
              },
            ],
          ),
          live: FeastLive(
            starts: _going().starts,
            ticks: _onTime().ticks,
            nudges: [
              FeastNudge(
                id: 'n',
                minutes: 5,
                kept: const {'pre', 'n1', 'n2', 'r1', 'r2', 's1', 's2', 'y1'},
                at: DateTime(2026, 12, 25, 13, 10),
              ),
            ],
          ),
        ),
      );
      expect(find.text('A clash the nudge has left behind'), findsNothing);
      Finder inNow(String text) =>
          find.descendant(of: _key('feast-now'), matching: find.text(text));
      // What is in comes out when it did; what is ahead waited five minutes.
      expect(inNow('THEN, AT 13:27'), findsOneWidget);
      expect(
        inNow('Take it out of the oven: Tins heating'),
        findsOneWidget,
        reason: 'a label naming no one thing is said whole',
      );
      await _done(tester);
    });

    testWidgets('the clock on the day arms the feast here, as it shows the '
        'Now card, whatever day the app last settled on', (tester) async {
      await _pump(
        tester,
        _phone,
        overrides: _overrides(live: _onTime(), today: DateTime(2026, 12, 24)),
      );
      expect(_key('feast-now'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FeastTimelineView)),
        listen: false,
      );
      await tester.pump();
      expect(
        container.read(cookTimersProvider).byId.keys,
        containsAll([
          for (final id in ['n2', 'r2', 'y2']) feastTimerId('f-1', id),
        ]),
        reason: 'what is in at 13:23 rings here',
      );
      await _done(tester);
    });

    testWidgets('any other day: no Now card, nothing to tick', (tester) async {
      final writes = _Writes();
      await _pump(
        tester,
        _tablet,
        overrides: _overrides(now: DateTime(2026, 12, 24, 18), feasts: writes),
      );
      expect(_key('feast-now'), findsNothing);
      await tester.tap(_key('feast-task-g1'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(writes.ticks, isEmpty);
      await _done(tester);
    });
  });
}
