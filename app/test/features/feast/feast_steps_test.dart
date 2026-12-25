/// *Steps* and *Ingredients*, as the plan's page opens on them: every
/// instruction whole on the tablet and the phone, its amounts under it, the
/// oven, free time and the table between the rows, ticking without anything
/// moving, late and due rows, and the list to get out.
library;

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_ingredients.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_timeline_view.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/recipes/domain/method_step.dart';
import 'package:ansi/features/recipes/domain/recipe.dart';
import 'package:ansi/shared/ansi_check_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/fake_timer_platform.dart';
import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';
import 'feast_kitchen.dart';

const _tablet = Size(1180, 820);
const _phone = Size(390, 844);

final _day = DateTime(2026, 12, 25);

final _feast = Feast(
  id: 'f-1',
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: 4,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60 + 30,
  eaterIds: const ['m-ada'],
  guests: 3,
  cooks: 1,
  dishes: const [],
);

Map<String, Object?> _task(
  String id,
  String dish,
  String label,
  String start,
  int minutes, {
  bool alone = false,
  Map<String, Object?>? station,
  List<String> sources = const [],
}) => {
  'id': id,
  'dish': dish,
  'label': label,
  'kind': alone ? 'passive' : 'hands',
  'start': start,
  'minutes': minutes,
  'station': ?station,
  'sources': sources,
};

const _cashews =
    'Grind 8 oz cashews in a food processor until they look like coarse '
    'breadcrumbs, then tip them into the largest mixing bowl you have';

final _plan = {
  'tasks': [
    _task(
      'peel',
      'nut-roast',
      'Peel parsnips: 3 for the nut roast (chop them too), 4 for the roasties',
      '11:35',
      10,
      sources: ['line:parsnip', 'line:ro-parsnip'],
    ),
    _task(
      'mush',
      'nut-roast',
      'Chop 8 oz white mushrooms',
      '11:57',
      3,
      sources: ['step:nut-roast.1'],
    ),
    _task(
      'grind',
      'nut-roast',
      _cashews,
      '12:00',
      2,
      sources: ['step:nut-roast.1'],
    ),
    _task(
      'boil',
      'nut-roast',
      'Boil the nut roast parsnips until tender',
      '12:10',
      15,
      alone: true,
      station: {'hob': 1},
    ),
    _task(
      'oven',
      'nut-roast',
      'Heat the oven to 200°C',
      '12:30',
      15,
      alone: true,
      station: {'oven': 'oven', 'shelf': 1, 'temp_c': 200},
    ),
    _task(
      'tip',
      'roasties',
      'Tip the parsnips and potatoes into the hot oil and turn to coat',
      '12:58',
      2,
      sources: ['step:roasties.1'],
    ),
  ],
};

final _setup = {
  'serve_at': '14:30',
  'kitchen': {
    'ovens': [
      {'id': 'oven', 'name': 'the oven', 'shelves': 2},
    ],
    'hob_rings': 4,
  },
  'cooks': 1,
  'dishes': [
    {'id': 'nut-roast', 'title': 'Nut Roast'},
    {'id': 'roasties', 'title': 'Roasties'},
  ],
  'required_sources': ['step:nut-roast.1', 'step:roasties.1'],
};

LineItem _line(String id, String name, double q, Unit unit, [String? note]) =>
    LineItem(
      id: id,
      ingredientId: 'i-${name.toLowerCase()}',
      ingredientName: name,
      quantity: q,
      unit: unit,
      note: note,
    );

final FeastCooked _cooked = (
  servings: 4,
  recipes: [
    Recipe(
      id: 'r1',
      title: 'Nut Roast',
      servingsBase: 4,
      groups: [
        IngredientGroup(
          id: 'g1',
          items: [
            _line('mush', 'White mushrooms', 8, oz, 'finely chopped'),
            _line('cash', 'Cashews', 8, oz),
            _line('parsnip', 'Parsnips', 3, _each, 'peeled and chopped'),
          ],
        ),
      ],
      methodSteps: const [
        MethodStep(
          tokens: [
            MethodRef(refs: ['mush'], label: 'mushrooms'),
            MethodRef(refs: ['cash'], label: 'cashews'),
          ],
        ),
      ],
    ),
    Recipe(
      id: 'r2',
      title: 'Roasties',
      servingsBase: 4,
      groups: [
        IngredientGroup(
          id: 'g2',
          items: [
            _line('ro-parsnip', 'Parsnips', 4, _each, 'peeled'),
            _line('potato', 'Potatoes', 1.5, kilogram),
            _line('oil', 'Vegetable oil', 4, tbsp),
          ],
        ),
      ],
      methodSteps: const [
        MethodStep(
          tokens: [
            MethodRef(refs: ['oil'], label: 'oil'),
            MethodRef(refs: ['ro-parsnip'], label: 'parsnips'),
            MethodRef(refs: ['potato'], label: 'potatoes'),
          ],
        ),
      ],
    ),
  ],
);

final Unit _each = unitById('piece')!;
final Unit kilogram = unitById('kg')!;

class _Repo implements FeastRepository {
  _Repo(this.live);

  final FeastLive live;
  final taps = <String>[];

  @override
  Stream<Feast?> watchFeast(String feastId) => Stream.value(_feast);

  @override
  Stream<FeastPlanRecord?> watchPlan(String feastId) => Stream.value(_record);

  @override
  Stream<FeastLive> watchLive(String feastId) => Stream.value(live);

  @override
  Future<void> tap(
    String feastId,
    FeastTap tap, {
    required DateTime at,
  }) async => taps.add(
    '${tap.starts.isEmpty ? '' : 'starts ${tap.starts.join(',')} '}'
            '${tap.finishes.isEmpty ? '' : 'ends ${tap.finishes.join(',')} '}'
            '${tap.slip == 0 ? '' : '+${tap.slip}'}'
        .trim(),
  );

  @override
  Future<void> untap(String feastId, FeastTap tap) async =>
      taps.add('back ${{...tap.starts, ...tap.finishes}.join(',')}');

  @override
  Future<String> extend(
    String feastId,
    String taskId, {
    required int minutes,
    required DateTime at,
    FeastTap? move,
  }) async {
    extended.add('$taskId:$minutes');
    return 'x-1';
  }

  final extended = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _record = FeastPlanRecord(
  feastId: 'f-1',
  plan: _plan,
  setup: _setup,
  fingerprint: 'fp',
);

Future<_Repo> _pump(
  WidgetTester tester,
  Size window, {
  DateTime? now,
  Set<String> ticked = const {},
  Map<String, DateTime> started = const {},
  List<FeastNudge> nudges = const [],
  bool reading = false,
  void Function(GoRouter router)? router,
}) async {
  final at = now ?? DateTime(2026, 12, 25, 12, 1);
  final live = FeastLive(
    ticks: {for (final id in ticked) id: at},
    nudges: nudges,
    starts: started,
  );
  final repo = _Repo(live);
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final overrides = <Override>[
    feastByIdProvider('f-1').overrideWith((ref) => Stream.value(_feast)),
    feastPlanRecordProvider('f-1').overrideWith((ref) => Stream.value(_record)),
    feastStandingProvider('f-1').overrideWith((ref) => FeastStanding.planned),
    feastCookedProvider('f-1').overrideWith((ref) => reading ? null : _cooked),
    todayProvider.overrideWithBuild(
      (ref, notifier) => DateTime(at.year, at.month, at.day),
    ),
    clockProvider.overrideWithValue(() => at),
    currentMemberIdProvider.overrideWithValue('m-ada'),
    membersProvider.overrideWith(
      (ref) => Stream.value(const [Member(id: 'm-ada', displayName: 'Ada')]),
    ),
    weekShapeProvider.overrideWithValue(WeekShape.monday),
    homeKitchenProvider.overrideWith(
      (ref) => Stream.value(HomeKitchen.firstGuess),
    ),
    feastLiveProvider('f-1').overrideWith((ref) => Stream.value(live)),
    feastRepositoryProvider.overrideWithValue(repo),
    ...timerOverrides(platform: FakeTimerPlatform()),
  ];
  const page = FeastTimelineView(feastId: 'f-1');
  if (router == null) {
    await tester.pumpAnsiApp(page, overrides: overrides);
  } else {
    await tester.pumpWidget(
      routedHost(
        initial: '/feasts/f-1',
        routes: {
          '/feasts/f-1': (_, _) => page,
          '/recipes/:id': (_, _) => const Text('the recipe'),
        },
        overrides: overrides,
        expose: router,
      ),
    );
  }
  await tester.pump();
  await tester.pump();
  return repo;
}

/// Unmounts the page, so its clocks stop before the test ends.
Future<void> _done(WidgetTester tester) async {
  // A tapped row's press lets go first.
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpWidget(const SizedBox.shrink());
}

Finder _key(String k) => find.byKey(ValueKey(k));

Finder _in(String key, String text) => find.descendant(
  of: _key(key),
  matching: find.textContaining(text, findRichText: true),
);

void main() {
  setUpAll(() async {
    await loadAnsiFonts();
    await loadLucideIcons();
  });

  for (final (name, window) in [('tablet', _tablet), ('phone', _phone)]) {
    group('on a $name', () {
      testWidgets('it opens on Steps: every step once, in time order, each '
          'instruction whole', (tester) async {
        await _pump(tester, window, now: DateTime(2026, 12, 24, 12));
        expect(tester.takeException(), isNull);
        expect(_key('feast-steps'), findsOneWidget);
        expect(_key('feast-timeline'), findsNothing);
        var above = double.negativeInfinity;
        for (final id in [
          'peel',
          'mush',
          'grind',
          'boil',
          'boil-out',
          'oven',
          'tip',
        ]) {
          final row = _key('feast-step-$id');
          expect(row, findsOneWidget, reason: id);
          expect(tester.getTopLeft(row).dy, greaterThan(above), reason: id);
          above = tester.getBottomLeft(row).dy;
        }
        // No row's words are cut, however long and however short the job.
        final paragraphs = tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: _key('feast-steps'),
            matching: find.byType(RichText),
          ),
        );
        for (final p in paragraphs) {
          expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
          expect(p.overflow, isNot(TextOverflow.ellipsis));
        }
        expect(find.text(_cashews), findsOneWidget);
        await _done(tester);
      });

      testWidgets('each job says where, how long and what it needs, amounts '
          'first', (tester) async {
        await _pump(tester, window, now: DateTime(2026, 12, 24, 12));
        expect(
          _in('feast-step-boil', ' · Hob · ring 1 · 15 min'),
          findsOneWidget,
        );
        expect(_in('feast-need-grind-cash', '8 oz Cashews'), findsOneWidget);
        expect(_key('feast-need-grind-mush'), findsNothing);
        expect(
          _in('feast-need-mush-mush', '8 oz White mushrooms'),
          findsOneWidget,
        );
        expect(
          _in('feast-need-peel-ro-parsnip', '4 Parsnips · Roasties'),
          findsOneWidget,
        );
        expect(_in('feast-need-tip-potato', '1.5 kg Potatoes'), findsOneWidget);
        await _done(tester);
      });

      testWidgets('Ingredients: a row each, every dish with its own amount, '
          'and a tap marks it got out', (tester) async {
        await _pump(tester, window);
        await tester.tap(_key('feast-view-ingredients'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(_key('feast-steps'), findsNothing);
        // One dish: its amount beside the name. Two: each beside its dish.
        expect(_in('feast-ingredient-i-cashews', '8 oz'), findsOneWidget);
        const parsnips = 'feast-ingredient-i-parsnips';
        for (final words in ['3', '4', 'Nut Roast', 'Roasties']) {
          expect(_in(parsnips, words), findsOneWidget, reason: words);
        }
        expect(_in(parsnips, 'peeled and chopped'), findsOneWidget);
        final row = _key(parsnips);
        await tester.ensureVisible(row);
        bool out() => tester
            .widget<AnsiCheckBox>(
              find.descendant(of: row, matching: find.byType(AnsiCheckBox)),
            )
            .checked;
        expect(out(), isFalse);
        await tester.tap(row);
        await tester.pump();
        expect(out(), isTrue);
        // It is still out after a look at the steps.
        await tester.tap(_key('feast-view-steps'));
        await tester.pump();
        await tester.tap(_key('feast-view-ingredients'));
        await tester.pump();
        expect(out(), isTrue);
        await _done(tester);
      });
    });
  }

  testWidgets('a job’s dish opens its recipe at its step, as this week cooks '
      'it, and ticks nothing', (tester) async {
    for (final window in [_tablet, _phone]) {
      late GoRouter router;
      final repo = await _pump(tester, window, router: (r) => router = r);
      final link = _key('feast-recipe-tip');
      await tester.ensureVisible(link);
      await tester.pump();
      expect(tester.getSize(link).height, greaterThanOrEqualTo(28));
      await tester.tap(link);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('the recipe'), findsOneWidget);
      expect(
        router.state.uri.toString(),
        '/recipes/r2?week=2026-12-21&step=0&servings=4',
      );
      expect(repo.taps, isEmpty);
      await _done(tester);
    }
  });

  testWidgets('on a tablet the dish key opens each recipe', (tester) async {
    late GoRouter router;
    await _pump(tester, _tablet, router: (r) => router = r);
    await tester.tap(_key('feast-key-nut-roast'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      router.state.uri.toString(),
      '/recipes/r1?week=2026-12-21&servings=4',
    );
    await _done(tester);
  });

  testWidgets('a plan moved earlier says nothing of what is done, nor of the '
      'table', (tester) async {
    await _pump(
      tester,
      _phone,
      now: DateTime(2026, 12, 25, 13, 30),
      ticked: {'peel', 'mush', 'grind', 'tip'},
      nudges: [
        FeastNudge(
          id: 'n',
          minutes: -35,
          kept: const {'peel', 'mush', 'grind'},
          at: DateTime(2026, 12, 25, 12, 5),
        ),
      ],
    );
    expect(find.textContaining('clash'), findsNothing);
    expect(_key('feast-timeline-clashes'), findsNothing);
    await _done(tester);
  });

  testWidgets('between the rows: the oven, time with nothing to do, and the '
      'table', (tester) async {
    await _pump(tester, _tablet, now: DateTime(2026, 12, 24, 12));
    expect(find.text('Oven on, 200°C'), findsOneWidget);
    expect(find.text('12 min free'), findsOneWidget);
    expect(_in('feast-steps-serve', '14:30'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('on the day a tap ticks a job off, a second undoes it, and a '
      'ticked row keeps its height', (tester) async {
    final repo = await _pump(tester, _tablet, ticked: {'peel'});
    await tester.ensureVisible(_key('feast-step-mush'));
    await tester.pump();
    final before = tester.getSize(_key('feast-step-mush'));
    await tester.tap(_key('feast-step-mush'));
    await tester.ensureVisible(_key('feast-step-peel'));
    await tester.pump();
    await tester.tap(_key('feast-step-peel'));
    await tester.pump();
    expect(repo.taps, ['ends mush', 'back peel']);
    await _done(tester);
    await _pump(tester, _tablet, ticked: {'peel', 'mush'});
    expect(tester.getSize(_key('feast-step-mush')), before);
    await _done(tester);
  });

  testWidgets('a job past its end and not ticked says it is late; it opens '
      'at the first not done', (tester) async {
    for (final window in [_tablet, _phone]) {
      await _pump(tester, window, ticked: {'peel'});
      expect(_in('feast-step-mush', 'late'), findsOneWidget);
      expect(_in('feast-step-grind', 'late'), findsNothing);
      expect(_in('feast-step-peel', 'late'), findsNothing);
      final view = tester.getRect(_key('feast-timeline-scroll'));
      final row = tester.getRect(_key('feast-step-mush'));
      expect(row.top, greaterThanOrEqualTo(view.top - 1));
      expect(row.top, lessThan(view.bottom));
      await _done(tester);
    }
  });

  testWidgets('a day away nothing is ticked, late or faded', (tester) async {
    final repo = await _pump(
      tester,
      _tablet,
      now: _day.subtract(const Duration(days: 1)),
    );
    await tester.tap(_key('feast-step-peel'));
    await tester.pump();
    expect(repo.taps, isEmpty);
    expect(find.textContaining('late', findRichText: true), findsNothing);
    await _done(tester);
  });

  testWidgets('while the recipes are read the steps stand without amounts, '
      'and Ingredients says so', (tester) async {
    await _pump(tester, _tablet, reading: true);
    expect(_key('feast-step-peel'), findsOneWidget);
    expect(_key('feast-need-peel-parsnip'), findsNothing);
    await tester.tap(_key('feast-view-ingredients'));
    await tester.pump();
    expect(find.text('Reading the recipes…'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('what cooks is put in with its button, early or late, and its '
      'way out waits further down', (tester) async {
    final repo = await _pump(tester, _phone);
    expect(_in('feast-step-boil-out', '15 min, once it’s on'), findsOneWidget);
    await tester.ensureVisible(_key('feast-do-boil'));
    await tester.pump();
    await tester.tap(_key('feast-do-boil'));
    await tester.pump();
    expect(repo.taps, ['starts boil']);
    await _done(tester);
  });

  testWidgets('once in, the way out counts down and takes it out; the foot '
      'says it wherever the list is', (tester) async {
    for (final window in [_tablet, _phone]) {
      final repo = await _pump(
        tester,
        window,
        now: DateTime(2026, 12, 25, 12, 14),
        ticked: {'peel', 'mush', 'grind'},
        started: {'boil': DateTime(2026, 12, 25, 12, 10)},
      );
      expect(_in('feast-step-boil-out', '11 min left'), findsOneWidget);
      if (window == _phone) {
        expect(_in('feast-timeline-foot', 'at 12:25'), findsOneWidget);
        expect(_in('feast-timeline-foot', '11 min'), findsOneWidget);
      } else {
        expect(_in('feast-timer-boil', 'at 12:25'), findsOneWidget);
      }
      // The way in is done, and a second tap takes it back.
      await tester.ensureVisible(_key('feast-ticked-boil'));
      await tester.pump();
      await tester.tap(_key('feast-ticked-boil'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(_key('feast-do-boil-out'));
      await tester.pump();
      await tester.tap(_key('feast-do-boil-out'));
      await tester.pump();
      expect(repo.taps, ['back boil', 'ends boil']);
      await _done(tester);
    }
  });

  testWidgets('time’s up: the Now card and its step both say so, with five '
      'more minutes or out', (tester) async {
    final repo = await _pump(
      tester,
      _phone,
      now: DateTime(2026, 12, 25, 12, 26),
      ticked: {'peel', 'mush', 'grind'},
      started: {'boil': DateTime(2026, 12, 25, 12, 10)},
    );
    expect(_in('feast-now', 'time’s up, 1 min ago'), findsOneWidget);
    expect(_in('feast-step-boil-out', 'time’s up'), findsOneWidget);
    await tester.tap(_key('feast-now-more'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(_key('feast-now-do'));
    await tester.pump();
    expect(repo.extended, ['boil:6'], reason: 'five from now');
    expect(repo.taps, ['ends boil']);
    await _done(tester);
  });

  testWidgets('a tap that moves dinner says so once, with Undo', (
    tester,
  ) async {
    final repo = await _pump(
      tester,
      _phone,
      now: DateTime(2026, 12, 25, 14, 20),
      ticked: {'peel', 'mush', 'grind', 'oven', 'tip'},
    );
    await tester.tap(_key('feast-now-do'));
    await tester.pump();
    await tester.pump();
    expect(repo.taps, ['starts boil +5']);
    expect(
      _in(
        'feast-said',
        'Nut roast parsnips on 130 min late, so dinner’s at 14:35.',
      ),
      findsOneWidget,
    );
    await tester.tap(_key('feast-said-undo'));
    await tester.pump();
    expect(repo.taps.last, 'back boil');
    expect(_key('feast-said'), findsNothing);
    await _done(tester);
  });

  testWidgets('it opens where the kitchen is, once that is known, with the '
      'step that is due in view', (tester) async {
    final kitchen = FeastKitchen(
      FeastLive(
        ticks: {
          for (final id in ['peel', 'heat', 'press'])
            id: DateTime(2026, 12, 25, 12, 56),
        },
        starts: {'heat': DateTime(2026, 12, 25, 12, 40)},
      ),
    );
    await pumpFeastKitchen(
      tester,
      feastPhone,
      kitchen,
      now: DateTime(2026, 12, 25, 13, 6),
    );
    final view = tester.getRect(_key('feast-timeline-scroll'));
    final due = tester.getRect(_key('feast-step-nut-in'));
    expect(due.top, greaterThanOrEqualTo(view.top));
    expect(due.bottom, lessThan(view.center.dy));
    // Two things should be on: the first leads, the other is next, and no
    // way out is named of what is not in.
    expect(_in('feast-now', 'Bake the nut roast'), findsOneWidget);
    expect(_in('feast-now', 'THEN, DUE AT 13:02'), findsOneWidget);
    expect(_in('feast-now', 'Boil the potatoes'), findsOneWidget);
    await _done(tester);
  });
}
