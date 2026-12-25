/// Sim smoke — FEAST: the home's kitchen, a feast made on the Week, planned
/// to a saved plan, edited, planned again to the round's limit and the
/// feast's cap, planned on another phone, failed on the key, and deleted —
/// with a screenshot of every screen on the way (`support/shots.dart`; run
/// with `make test-sim FILE=feast SHOTS=<dir>` to keep them).
///
/// Everything is real — the app, the local Supabase, live PowerSync, the
/// Dart checker — except the `feast-plan` server, which no smoke may run
/// (it would call Claude): `support/feast_server.dart` plays it at
/// [feastRunRepositoryProvider], moving each run only when the flow says,
/// and the household reads as keyed, as the import files do
/// (`SmokeStack.openLibraryWithLocalImport` says why). The plans it keeps
/// are built from the run's own inputs the way the server builds its first
/// turn (`support/feast.dart`), so the one saved passes the checker for
/// real, and are written to the feast's plan row as sync would bring them.
///
/// The flow, in order: Account's kitchen not set; *new feast* on the week's
/// last day, the form empty and filled (two cooks, four dishes through
/// the meal picker, Scale to); *Plan the feast* meets the first-time kitchen
/// sheet, and *Later*; the kitchen set in Account (two ovens, shelves,
/// sheets, rings by size); planning from the row's title — the recipes part
/// way, started on this phone and fine to lock, the timings, a clash
/// answered by tap and one by typing, Ready; the plan's timeline (a phone's
/// one column of every job, its Timers and the serving line; a tablet's lane
/// per dish, the ovens' strips and where each thing is), and the same page
/// on the day mid-cook with the clock set (what is in the ovens counting
/// down once it is said to be in, the Now card amber with a job over), and
/// at the day's first jobs (each prompting as it starts, both ticked fifteen
/// minutes ahead), the nut roast put in six minutes late and undone, and
/// *Edit plan*; Edit's *Plan again* and *Done*; a week line
/// edit, the timeline out of date and the row's *plan again*; the limit
/// (*Keep planning* sends the next round), the cap (*Allow another $5*),
/// *Start over*, *Use it as it is* and the timeline with its clashes kept; a
/// second feast being planned on Jun's phone, *planning* on its row, and the
/// key's refusal in a sentence; *Delete the feast* with the undo toast; next
/// week copied from this one, the feast with it and marked *not planned*;
/// and Account
/// once Jun has added a second home: the home cards, *Every home*'s portion
/// rows with Jun away, and Ada's portion typed as 2/3.
///
/// The screens are the same on a phone and a tablet; only the Week's doors
/// differ, and `support/feast.dart` takes each its own way.
///
/// Local gate `make test-sim FILE=feast`; CI runs it only on demand
/// (`sim.yml`). Needs the local backend running (`make db-up`) with the
/// feast tables in its sync rules, and the usual `--dart-define`s.
library;

import 'dart:convert';

import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart'
    show claudeKeyProvider;
import 'package:ansi/features/account/domain/claude_key_repository.dart'
    show ClaudeKey, ClaudeKeyState;
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/data/feast_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:ansi/features/feast/presentation/feast_on_the_day.dart';
import 'package:ansi/features/feast/presentation/feast_planning_view.dart'
    show feastSafeToLock;
import 'package:ansi/features/planning/data/planning_repository_impl.dart'
    show copiedFeastRowId;
import 'package:ansi/features/planning/data/week_variant_repository_impl.dart';
import 'package:ansi/features/planning/presentation/week_header.dart'
    show WeekSwitcher;
import 'package:ansi/features/planning/presentation/week_view_models.dart'
    show clockProvider;
import 'package:ansi/features/recipes/domain/line_override.dart';
import 'package:ansi/features/timers/data/timer_providers.dart';
import 'package:ansi/features/timers/domain/cook_timer.dart' show feastTimerId;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart' show ProviderScope;
import 'package:integration_test/integration_test.dart';
import 'package:powersync/powersync.dart' show PowerSyncDatabase;

import '../test/helpers/fake_timer_platform.dart';
import 'support/drive.dart';
import 'support/feast.dart';
import 'support/feast_server.dart';
import 'support/shots.dart';
import 'support/stack.dart';
import 'support/week.dart' show isoDate;

/// What every breakdown task holds for, and so every plan task may.
const _holds = 60;

const _ovenQuestion = {
  'topic': 'oven',
  'question':
      'The nut roast wants 190° and the stuffing 160°, both at 12:50. '
      'What do you want to do?',
  'options': [
    {
      'label': 'Stuffing in the second oven',
      'description': 'Each at its own temperature.',
    },
    {
      'label': 'Both at 180°',
      'description': 'One oven. Both cook a little off what they say.',
    },
  ],
};

const _timingQuestion = {
  'topic': 'timing',
  'question':
      'The gravy is ready at 13:20 and would sit 40 minutes before you eat. '
      'What do you want to do?',
  'options': [
    {'label': 'Make it last', 'description': 'It goes on at 13:40.'},
    {
      'label': 'Keep it warm',
      'description': 'On a low ring, stirred now and then.',
    },
  ],
};

const _typed = 'Make it while the roast rests';

/// Pumps until [done], for what the app does off screen; fails after
/// [timeout].
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out after $timeout');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Map<String, Object?>? _json(Object? text) =>
    text == null ? null : jsonDecode(text as String) as Map<String, Object?>;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SmokeStack stack;

  /// The app's clock, when the flow sets it: the timeline is shot on the
  /// feast's day, mid-cook, and nothing else reads the clock meanwhile.
  DateTime? clockAt;

  setUpAll(() async => stack = await SmokeStack.start());
  tearDownAll(() => stack.dispose());

  testWidgets('feast: kitchen, form, planning, edits, the limit, '
      'another phone, a refusal, delete', (tester) async {
    ignoreForuiSemanticsAssertion();
    final db = stack.db;
    final server = SmokeFeastServer(
      db,
      householdId: stack.householdId,
      device: _thisPhone,
      holdsMinutes: _holds,
    );
    addTearDown(server.dispose);
    final timers = FakeTimerPlatform();
    await stack.openLibrary(
      tester,
      overrides: [
        claudeKeyProvider.overrideWithValue(
          const ClaudeKey(state: ClaudeKeyState.set),
        ),
        feastRunRepositoryProvider.overrideWithValue(server),
        feastDeviceProvider.overrideWith((ref) async => _thisPhone),
        clockProvider.overrideWithValue(() => clockAt ?? DateTime.now()),
        // No real notification asks or rings in a smoke: the feast's
        // timers and prompts land here.
        ...timerOverrides(platform: timers),
      ],
    );
    final dishes = await seedFeastRecipes(db, householdId: stack.householdId);
    await stack.waitForSyncRoundTrip(tester);
    final members = await db.getAll(
      'SELECT id, display_name FROM household_member ORDER BY sort_order',
    );
    final adaId = members.first['id'] as String;
    final junId = members.last['id'] as String;
    server.memberId = adaId;
    final weekStart = WeekShape.monday.weekStartOf(DateTime.now());
    // The week's last day is never gone by, so it always plans.
    const dayIndex = 6;
    final day = WeekShape.monday.labelFull(dayIndex);

    // ------------------------------------------------------------------
    // Account → the home card's Kitchen row, before it is set.
    // ------------------------------------------------------------------
    await openAccount(tester);
    await scrollTo(tester, find.byKey(const ValueKey('kitchen-row')));
    expect(find.text('not set yet'), findsOneWidget);
    await shoot(tester, 'account-kitchen-not-set');
    await tapBack(tester);

    // ------------------------------------------------------------------
    // Week → the last day's *new feast* → the form, empty then filled.
    // ------------------------------------------------------------------
    await tapTab(tester, FLucideIcons.calendarDays);
    await openDay(tester, day);
    final door = newFeastDoor(tester, day);
    await showOnWeek(tester, day, door);
    await shoot(tester, 'week-new-feast-door');
    await tester.tap(door);
    await pumpUntilFound(tester, find.text('New feast'));
    expect(_submitLabel(tester), 'Plan the feast');
    expect(_submitEnabled(tester), isFalse, reason: 'grey until it can plan');
    await shoot(tester, 'feast-form-empty');

    await tester.enterText(
      fieldIn(find.byKey(const ValueKey('feast-name'))),
      'Christmas dinner',
    );
    await _tapInForm(tester, find.byKey(const ValueKey('feast-guests-more')));
    await _tapInForm(tester, find.byKey(const ValueKey('feast-guests-more')));
    // One cook unless the feast says more; nobody is named.
    await _tapInForm(tester, find.byKey(const ValueKey('feast-cooks-more')));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('feast-cooks'))).data,
      '2',
    );
    await shoot(tester, 'feast-form-cooks');

    for (final (i, dish) in dishes.indexed) {
      await _tapInForm(tester, find.byKey(const ValueKey('feast-add-dish')));
      await pumpUntilFound(tester, find.text('Add a meal'));
      await settleBriefly(tester);
      if (i == 0) await shoot(tester, 'feast-form-meal-picker');
      // The picker's list is lazy, and a tall dialog's is not much taller:
      // a later dish is scrolled to. The picker is the top route, so its
      // list is the last one in the tree.
      await tester.scrollUntilVisible(
        find.text(dish.title),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text(dish.title).last);
      await settleBriefly(tester);
    }
    await _tapInForm(tester, find.byKey(const ValueKey('feast-scale-to')));
    await pumpUntilFound(tester, find.text('Nut Roast (serves 6)'));
    await shoot(tester, 'feast-form-scale-to');
    await tester.tap(find.text('Nut Roast (serves 6)').last);
    await settleBriefly(tester);
    expect(
      find.text('Every dish is made for 6, so 2 portions are left over.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('feast-name')));
    await settleBriefly(tester);
    await shoot(tester, 'feast-form-filled');
    await tester.ensureVisible(find.byKey(const ValueKey('feast-submit')));
    await settleBriefly(tester);
    expect(_submitEnabled(tester), isTrue);
    await shoot(tester, 'feast-form-filled-foot');

    // *Plan the feast* saves, and planning asks for the kitchen first.
    await tester.tap(find.byKey(const ValueKey('feast-submit')));
    await pumpUntilFound(tester, find.text('What’s in your kitchen?'));
    expect(server.asked, isEmpty, reason: 'nothing is asked for before it');
    await shoot(tester, 'planning-first-kitchen');
    await tester.tap(find.widgetWithText(FButton, 'Later'));

    final feast = await _feastNamed(tester, stack, 'Christmas dinner');
    final feastId = feast['id']! as String;
    expect(feast['guests'], 2);
    expect(feast['eat_at'], '14:00');
    expect(feast['scale_to_recipe_id'], dishes.first.id);
    expect(feast['cooks'], 2);
    expect((jsonDecode(feast['eaters']! as String) as List).toSet(), {
      adaId,
      junId,
    });
    final entries = await db.getAll(
      'SELECT recipe_id FROM plan_entry WHERE feast_id = ? '
      'AND deleted_at IS NULL ORDER BY sort_order',
      [feastId],
    );
    expect(
      [for (final e in entries) e['recipe_id']],
      [for (final d in dishes) d.id],
      reason: 'one ordinary meal per dish, pointing at the feast',
    );

    final title = find.byKey(ValueKey('feast-title-$feastId'));
    await showOnWeek(tester, day, title);
    if (isWide(tester)) {
      // The agenda names the feast once, as the pane and the phone do, and
      // none of its dishes.
      expect(
        find.textContaining('Christmas dinner', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining(dishes.first.title, findRichText: true),
        findsNothing,
      );
    }
    expect(
      find.byKey(ValueKey('feast-not-planned-$feastId')),
      findsOneWidget,
      reason: 'a feast with no plan yet says so',
    );
    await shoot(tester, 'week-feast-unplanned');

    // ------------------------------------------------------------------
    // Account → Kitchen: the kitchen set — two ovens, shelves, sheets,
    // rings, from the first guess (one oven, 2 shelves, 1 sheet, 4 medium).
    // ------------------------------------------------------------------
    await openAccount(tester);
    await scrollTo(tester, find.byKey(const ValueKey('kitchen-row')));
    await tester.tap(find.byKey(const ValueKey('kitchen-row')));
    await settleBriefly(tester);
    // Each tap saves a whole kitchen made from the one on screen, so the
    // next waits for the last to land, as a person's slower finger would.
    Future<HomeKitchen?> kitchen() async => HomeKitchen.tryParse(
      _json(
        (await db.getOptional('SELECT kitchen FROM household WHERE id = ?', [
          feast['household_id'],
        ]))?['kitchen'],
      ),
    );
    Future<void> tap(
      Finder target,
      String what,
      bool Function(HomeKitchen k) landed,
    ) async {
      await scrollTo(tester, target);
      await tester.tap(target.first);
      await settleBriefly(tester);
      await waitForDb(tester, () async {
        final k = await kitchen();
        return k != null && landed(k);
      }, 'the kitchen to save $what');
      await settleBriefly(tester);
    }

    // The new oven copies the last, so it comes first: 2 shelves, 1 sheet.
    await tap(
      find.byKey(const ValueKey('kitchen-add-oven')),
      'a second oven',
      (k) => k.ovens.length == 2,
    );
    await tap(
      _step('kitchen-shelves-0', FLucideIcons.plus),
      'oven 1 → 3 shelves',
      (k) => k.ovens.first.shelves == 3,
    );
    await tap(
      _step('kitchen-sheets-0', FLucideIcons.plus),
      'oven 1 → 2 sheets',
      (k) => k.ovens.first.sheets == 2,
    );
    await tap(
      _step('kitchen-small', FLucideIcons.plus),
      'small → 1',
      (k) => k.small == 1,
    );
    for (final n in [3, 2]) {
      await tap(
        _step('kitchen-medium', FLucideIcons.minus),
        'medium → $n',
        (k) => k.medium == n,
      );
    }
    for (final n in [1, 2]) {
      await tap(
        _step('kitchen-large', FLucideIcons.plus),
        'large → $n',
        (k) => k.large == n,
      );
    }
    expect((await kitchen())?.toJson(), {
      'ovens': [
        {'shelves': 3, 'sheets': 2},
        {'shelves': 2, 'sheets': 1},
      ],
      'rings': {'small': 1, 'medium': 2, 'large': 2},
    }, reason: 'every tap kept, none lost to the next');
    await scrollTo(tester, find.text('Oven 1'));
    await centerOn(tester, find.text('Oven 1'));
    await shoot(tester, 'account-kitchen-ovens');
    await scrollTo(tester, find.byKey(const ValueKey('kitchen-large')));
    await shoot(tester, 'account-kitchen-rings');
    await tapBack(tester);
    await tapBack(tester);

    // ------------------------------------------------------------------
    // Planning from the row's title: the recipes, the timings, two
    // questions, a failed check, a passing submit.
    // ------------------------------------------------------------------
    await tapTab(tester, FLucideIcons.calendarDays);
    await showOnWeek(tester, day, title);
    await tester.tap(title);
    await pumpUntilFound(tester, find.text('Going through the recipes'));
    final run1 = await _askedFor(tester, server, feastId);
    expect(server.requestOf(run1).dishes, hasLength(dishes.length));
    server
      ..recipes(run1)
      ..dish(run1, 0, FeastDishProgress.done, took: const Duration(seconds: 4))
      ..dish(run1, 1, FeastDishProgress.done, took: const Duration(seconds: 6))
      ..dish(run1, 2, FeastDishProgress.going);
    await pumpUntilFound(tester, find.byIcon(FLucideIcons.check));
    await pumpUntilFound(tester, find.textContaining('On this phone'));
    expect(find.text(feastSafeToLock), findsOneWidget);
    expect(find.byKey(const ValueKey('feast-stop-planning')), findsOneWidget);
    await shoot(tester, 'planning-recipes');
    server.timings(run1);
    await pumpUntilFound(tester, find.text('Working out the timings'));
    expect(
      find.textContaining('Four dishes, two ovens, two cooks.'),
      findsOneWidget,
    );
    await shoot(tester, 'planning-timings');
    server.ask(run1, 'q1', _ovenQuestion);

    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-option-0')));
    await shoot(tester, 'question-oven');
    await tester.tap(find.byKey(const ValueKey('feast-option-0')));
    // The answer joins the rows with who chose it, in one line: the
    // option's own words on the closing sheet are not it.
    await pumpUntilFound(
      tester,
      find.text('Stuffing in the second oven · you chose'),
    );
    await settleBriefly(tester);
    await shoot(tester, 'planning-timings-answered');
    server.ask(run1, 'q2', _timingQuestion);

    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('feast-something-else')),
    );
    await shoot(tester, 'question-timing');
    await tester.tap(find.byKey(const ValueKey('feast-something-else')));
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-other')));
    await tester.enterText(
      fieldIn(find.byKey(const ValueKey('feast-other'))),
      _typed,
    );
    await settleBriefly(tester);
    await shoot(tester, 'question-other-typed');
    await tester.tap(find.byKey(const ValueKey('feast-other-send')));
    await _pumpUntil(tester, () => server.replies.length == 2);
    await server.plan(run1);

    await pumpUntilFound(tester, find.text('Planned'));
    expect(find.text('2 questions, answered'), findsOneWidget);
    await shoot(tester, 'planning-ready');

    expect([for (final r in server.replies) r.toolUseId], ['q1', 'q2']);
    expect(
      [for (final r in server.replies) r.answer],
      ['Stuffing in the second oven', _typed],
    );
    await stack.waitForSyncRoundTrip(tester);
    final saved = await _planRow(db, feastId);
    expect(saved['clashes'], isNull);
    expect((saved['spent_usd'] as num?) ?? 0, greaterThan(0));
    expect(
      checkFeast(
        FeastSetup.fromJson(_json(saved['setup'])),
        FeastPlan.fromJson(_json(saved['plan'])),
      ),
      isEmpty,
      reason: 'the saved plan passes the checker',
    );
    final firstFingerprint = saved['fingerprint'];

    // ------------------------------------------------------------------
    // The plan's timeline: a lane per dish, and only dishes. Read the day
    // before the feast: the feast is this week's Sunday, so on a Sunday
    // afternoon the real clock would put it already eaten.
    // ------------------------------------------------------------------
    final feastDay = WeekShape.monday.dateFor(weekStart, dayIndex);
    clockAt = DateTime(feastDay.year, feastDay.month, feastDay.day - 1, 12);
    await openFeastTimeline(tester);
    if (isWide(tester)) {
      // Frame A: a lane for each of the four dishes, holding everything
      // that dish needs, and none for an oven place or a ring. The two
      // ovens the plan uses are a strip each beside the clock, the second's
      // coming on a pill over the lanes, and each block says where it is.
      // Nobody is named.
      expect(keyedCount('feast-lane-dish-'), dishes.length);
      expect(keyedCount('feast-head-dish-'), dishes.length);
      expect(keyedCount('feast-lane-oven-'), 0);
      expect(keyedCount('feast-lane-ring-'), 0);
      expect(keyedCount('feast-lane-cook-'), 0);
      expect(keyedCount('feast-strip-'), 2, reason: 'one figure per oven');
      expect(find.textContaining('oven 2 on, 160°C'), findsOneWidget);
      for (final (id, place) in [
        ('nut-roast', 'Oven 1 · top shelf'),
        ('roasties-roast', 'Oven 1 · top shelf'),
        ('stuffing-bake', 'Oven 2 · top shelf'),
      ]) {
        final block = find.byKey(ValueKey('feast-passive-$id'));
        expect(
          find.ancestor(
            of: block,
            matching: find.byWidgetPredicate(
              (w) => switch (w.key) {
                ValueKey<String>(:final value) => value.startsWith(
                  'feast-lane-dish-',
                ),
                _ => false,
              },
            ),
          ),
          findsOneWidget,
          reason: '$id sits in its dish’s lane',
        );
        expect(
          find.descendant(of: block, matching: find.textContaining(place)),
          findsOneWidget,
          reason: '$id says where it is',
        );
      }
      expect(
        find.byKey(const ValueKey('feast-task-gravy-simmer')),
        findsOneWidget,
      );
      expect(
        find.text('4 dishes · 2 cooks · eat at 14:00', findRichText: true),
        findsOneWidget,
      );
      // The side column keys each dish's colour.
      expect(keyedCount('feast-key-'), dishes.length);
      expect(find.byKey(const ValueKey('feast-serve-rule')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('feast-timeline-back')),
        findsOneWidget,
        reason: 'full screen, with its own way back',
      );
      await shoot(tester, 'timeline-tablet');
    } else {
      // Frame C: every job in one column, two at once side by side, no
      // cook to switch to, and a thin bar for each of the three dishes in
      // an oven.
      expect(find.byKey(const ValueKey('feast-lane-hands')), findsOneWidget);
      expect(keyedCount('feast-lane-'), 1);
      expect(keyedCount('feast-cook-'), 0);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('feast-lane-hands')),
          matching: find.byKey(const ValueKey('feast-task-onions-prep')),
        ),
        findsOneWidget,
        reason: 'the job beside the nut roast’s chopping',
      );
      expect(keyedCount('feast-rail-'), 3);
      await shoot(tester, 'timeline-phone');

      await tester.tap(find.byKey(const ValueKey('feast-foot-timers')));
      await pumpUntilFound(tester, find.text('Timers'));
      await settleBriefly(tester);
      expect(keyedCount('feast-timer-'), 0, reason: 'nothing is in yet');
      expect(keyedCount('feast-key-'), dishes.length, reason: 'the dish key');
      await shoot(tester, 'timeline-timers');
      await tester.tap(find.text('Close').last);
      await settleBriefly(tester);

      final serve = find.byKey(const ValueKey('feast-serve-rule'));
      await tester.scrollUntilVisible(
        serve,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('feast-timeline-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await settleBriefly(tester);
      await shoot(tester, 'timeline-phone-serving');
    }
    await leaveFeastTimeline(tester);
    clockAt = null;

    // ------------------------------------------------------------------
    // The same page on the day, mid-cook: the clock set to 13:47, the nut
    // roast three minutes from done, the stuffing and the roasties still in,
    // the gravy simmering, and the prep long ended.
    // ------------------------------------------------------------------
    DateTime onTheDay(int hour, int minute) =>
        DateTime(feastDay.year, feastDay.month, feastDay.day, hour, minute);
    clockAt = onTheDay(13, 47);
    await openFeastTimeline(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey('feast-timeline'))),
      listen: false,
    );
    // Nothing starts by itself: the three in the ovens ring here once the
    // kitchen has said each is in, with what is left of it.
    final ovenTimers = [
      for (final id in ['nut-roast', 'stuffing-bake', 'roasties-roast'])
        feastTimerId(feastId, id),
    ];
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-now')));
    expect(container.read(cookTimersProvider).byId, isEmpty);
    final feasts = container.read(feastRepositoryProvider);
    const nutIn = FeastTap(cause: 'nut-roast', starts: {'nut-roast'});
    const restIn = FeastTap(
      cause: 'roasties-roast',
      starts: {'roasties-roast', 'stuffing-bake'},
    );
    await feasts.tap(feastId, nutIn, at: onTheDay(12, 50));
    await feasts.tap(feastId, restIn, at: onTheDay(13, 20));
    // The runner reads the plan on its own, so give its reads a moment.
    await _pumpUntil(
      tester,
      () => container.read(cookTimersProvider).byId.length >= 3,
    );
    expect(
      container.read(cookTimersProvider).byId.keys,
      unorderedEquals(ovenTimers),
    );
    expect(timers.asked, greaterThan(0), reason: 'asked as the feast arms');
    await pumpUntilFound(tester, find.text('3 min'));
    // Nothing ticked by 13:47: the card holds the longest over, in amber.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('feast-now')),
        matching: find.text('STILL GOING?'),
      ),
      findsOneWidget,
    );
    if (isWide(tester)) {
      await shoot(tester, 'timeline-live-tablet');
    } else {
      await shoot(tester, 'timeline-live-phone');
      await tester.tap(find.byKey(const ValueKey('feast-foot-timers')));
      await pumpUntilFound(tester, find.text('Timers'));
      await settleBriefly(tester);
      for (final id in ['nut-roast', 'stuffing-bake', 'roasties-roast']) {
        expect(find.byKey(ValueKey('feast-timer-$id')), findsOneWidget);
      }
      await shoot(tester, 'timeline-live-timers');
      await tester.tap(find.text('Close').last);
      await settleBriefly(tester);
    }
    await leaveFeastTimeline(tester);
    // Disarmed before its timers stop, so the stops are not ticks.
    void disarm() {
      container.invalidate(feastOnTheDayProvider(feastId));
      final held = container.read(cookTimersProvider.notifier);
      for (final id in [...container.read(cookTimersProvider).byId.keys]) {
        held.stop(id);
      }
    }

    disarm();
    // Taken back, as *Undo* does: the day starts again below.
    await feasts.untap(feastId, nutIn);
    await feasts.untap(feastId, restIn);

    // ------------------------------------------------------------------
    // The day's first jobs at 12:15: each prompts as its start comes
    // round; both ticked at once are fifteen minutes ahead.
    // ------------------------------------------------------------------
    clockAt = onTheDay(12, 15);
    await openFeastTimeline(tester);
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-now')));
    await _pumpUntil(tester, () => timers.prompted.length >= 2);
    expect(timers.prompted, hasLength(2), reason: '${timers.prompted}');
    expect(
      timers.prompted.first,
      contains('Chop the almonds and onion for the nut roast'),
    );
    expect(timers.prompted.first, contains('start by 12:15'));
    await shoot(tester, 'timeline-day-start');

    for (final id in ['nut-chop', 'onions-prep']) {
      final job = find.byKey(ValueKey('feast-task-$id'));
      await tester.ensureVisible(job);
      await settleBriefly(tester);
      await tester.tap(job);
      await pumpUntilFound(tester, find.byKey(ValueKey('feast-ticked-$id')));
    }
    await pumpUntilFound(tester, find.text('15 minutes ahead'));
    expect(
      (await db.getAll(
        'SELECT task_id FROM feast_tick '
        'WHERE feast_id = ? AND deleted_at IS NULL ORDER BY task_id',
        [feastId],
      )).map((r) => r['task_id']),
      ['nut-chop', 'onions-prep'],
    );
    await shoot(tester, 'timeline-ticked-early');

    await leaveFeastTimeline(tester);
    disarm();

    // ------------------------------------------------------------------
    // The nut roast goes in six minutes late: *It's in* on the Now card
    // starts its timer and dinner moves by what that costs; *Undo* takes
    // both back. Then the same plan in *Edit*.
    // ------------------------------------------------------------------
    clockAt = onTheDay(12, 56);
    await openFeastTimeline(tester);
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-now-do')));
    await tester.tap(find.byKey(const ValueKey('feast-now-do')));
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-said')));
    Future<List<Object?>> live(String table, String column) async => [
      for (final row in await db.getAll(
        'SELECT $column FROM $table WHERE feast_id = ? AND deleted_at IS NULL',
        [feastId],
      ))
        row[column],
    ];
    expect(await live('feast_start', 'task_id'), ['nut-roast']);
    expect(await live('feast_nudge', 'minutes'), [6]);
    await shoot(tester, 'timeline-in-late');
    await tester.tap(find.byKey(const ValueKey('feast-said-undo')));
    await pumpUntilGone(tester, find.byKey(const ValueKey('feast-said')));
    await _pumpUntil(
      tester,
      () => container.read(cookTimersProvider).byId.isEmpty,
    );
    expect(await live('feast_start', 'task_id'), isEmpty);
    expect(await live('feast_nudge', 'minutes'), isEmpty);

    await tester.tap(find.byKey(const ValueKey('feast-edit-open')));
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-edit')));
    await settleBriefly(tester);
    await shoot(tester, 'plan-edit');
    await tester.tap(find.byKey(const ValueKey('feast-edit-done')));
    await pumpUntilGone(tester, find.byKey(const ValueKey('feast-edit')));
    await tester.tap(find.byKey(const ValueKey('feast-view-timeline')));
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-timeline')));
    await leaveFeastTimeline(tester);
    disarm();
    clockAt = null;
    await tapBack(tester);

    await showOnWeek(tester, day, title);
    expect(find.byKey(ValueKey('feast-plan-again-$feastId')), findsNothing);
    expect(find.byKey(ValueKey('feast-not-planned-$feastId')), findsNothing);
    await shoot(tester, 'week-feast-planned');

    // ------------------------------------------------------------------
    // Edit: a new time asks to plan again; a new name alone is Done.
    // ------------------------------------------------------------------
    final avatars = find.byKey(ValueKey('feast-eaters-$feastId'));
    await tester.tap(avatars);
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-submit')));
    expect(_submitLabel(tester), 'Done');
    await _tapInForm(tester, find.text('13:00'));
    expect(_submitLabel(tester), 'Plan again');
    await tester.ensureVisible(find.byKey(const ValueKey('feast-submit')));
    await settleBriefly(tester);
    await shoot(tester, 'edit-time-plan-again');
    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await settleBriefly(tester);

    await tester.tap(avatars);
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-submit')));
    await tester.enterText(
      fieldIn(find.byKey(const ValueKey('feast-name'))),
      'Christmas lunch',
    );
    await settleBriefly(tester);
    expect(_submitLabel(tester), 'Done');
    await shoot(tester, 'edit-name-done');
    await _tapInForm(tester, find.byKey(const ValueKey('feast-submit')));
    await _feastNamed(tester, stack, 'Christmas lunch');
    await showOnWeek(tester, day, find.text('Christmas lunch'));
    expect((await _planRow(db, feastId))['fingerprint'], firstFingerprint);
    expect(find.byKey(ValueKey('feast-plan-again-$feastId')), findsNothing);
    await shoot(tester, 'week-feast-renamed');

    // ------------------------------------------------------------------
    // A change made elsewhere: the gravy's oil left out for this week.
    // ------------------------------------------------------------------
    final gravy = dishes.last;
    await SqliteWeekVariantRepository(
      db,
      householdId: feast['household_id']! as String,
    ).saveOverrides(
      weekStart,
      gravy.id,
      overrides: [
        LineOverride(
          action: LineOverrideAction.exclude,
          recipeLineItemId: gravy.lines['Olive Oil'],
          ingredientName: 'Olive Oil',
        ),
      ],
    );
    final again = find.byKey(ValueKey('feast-plan-again-$feastId'));
    await showOnWeek(tester, day, again);
    await shoot(tester, 'week-plan-again-mark');

    // The title still opens the old plan, which says it is out of date.
    await tester.tap(title);
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('feast-timeline-plan-again')),
    );
    await settleBriefly(tester);
    await shoot(tester, 'timeline-out-of-date');
    await leaveFeastTimeline(tester);
    await showOnWeek(tester, day, again);

    // ------------------------------------------------------------------
    // Planning again to the limit: Keep planning, Start over, Use it as
    // it is.
    // ------------------------------------------------------------------
    final again1 = server.asked.length;
    await tester.tap(again);
    final run2 = await _askedFor(tester, server, feastId, after: again1);
    server.recipes(run2);
    for (var i = 0; i < dishes.length - 1; i++) {
      server.dish(run2, i, FeastDishProgress.doneBefore);
    }
    server.dish(run2, dishes.length - 1, FeastDishProgress.going);
    await pumpUntilFound(tester, find.text('done last time'));
    expect(find.text('done last time'), findsNWidgets(dishes.length - 1));
    await shoot(tester, 'planning-recipes-again');
    server
      ..timings(run2)
      ..notQuite(run2);

    await pumpUntilFound(tester, find.text('Not quite there'));
    expect(find.textContaining('Spent so far:'), findsOneWidget);
    await shoot(tester, 'not-quite-there');
    final keep = find.byKey(const ValueKey('feast-keep-planning'));
    await tester.ensureVisible(find.byKey(const ValueKey('feast-use-as-is')));
    await settleBriefly(tester);
    await shoot(tester, 'not-quite-there-foot');
    await tester.ensureVisible(keep);
    await tester.tap(keep);
    await _pumpUntil(
      tester,
      () => server.replies.last.kind == FeastReplyKind.keepPlanning,
    );
    expect(
      server.replies.last.round,
      1,
      reason: 'Keep planning names the round it carries on from',
    );
    await pumpUntilFound(tester, find.text('Working out the timings'));

    // The feast's cap: Allow another $5.
    server.notQuite(run2, capped: true);
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('feast-allow-more')),
    );
    expect(find.text(r'Allow another $5'), findsOneWidget);
    expect(find.textContaining(r'up to $10 for this feast'), findsOneWidget);
    await shoot(tester, 'not-quite-capped');
    // The clashes listed above it can push it below the fold.
    final allow = find.byKey(const ValueKey('feast-allow-more'));
    await tester.ensureVisible(allow);
    await settleBriefly(tester);
    await tester.tap(allow);
    await _pumpUntil(
      tester,
      () => server.replies.last.kind == FeastReplyKind.allowMore,
    );
    await pumpUntilFound(tester, find.text('Working out the timings'));
    server.notQuite(run2);
    await pumpUntilFound(tester, find.text('Not quite there'));

    final over = find.byKey(const ValueKey('feast-start-over'));
    await tester.ensureVisible(over);
    final again2 = server.asked.length;
    await tester.tap(over);
    final run3 = await _askedFor(tester, server, feastId, after: again2);
    server.recipes(run3);
    for (var i = 0; i < dishes.length; i++) {
      server.dish(run3, i, FeastDishProgress.doneBefore);
    }
    server
      ..timings(run3)
      ..notQuite(run3);
    await pumpUntilFound(tester, find.text('Not quite there'));

    final asIs = find.byKey(const ValueKey('feast-use-as-is'));
    await tester.ensureVisible(asIs);
    await tester.tap(asIs);
    await _pumpUntil(
      tester,
      () => server.replies.last.kind == FeastReplyKind.useAsIs,
    );
    await pumpUntilFound(tester, find.text('Planned'));
    expect(find.textContaining('still don’t fit'), findsOneWidget);
    await shoot(tester, 'ready-clashes-kept');
    await stack.waitForSyncRoundTrip(tester);
    final kept = await _planRow(db, feastId);
    expect(_jsonList(kept['clashes']), isNotEmpty);
    expect(kept['fingerprint'], isNot(firstFingerprint));
    expect(
      checkFeast(
        FeastSetup.fromJson(_json(kept['setup'])),
        FeastPlan.fromJson(_json(kept['plan'])),
      ),
      hasLength(_jsonList(kept['clashes']).length),
      reason: 'what was kept is what the checker still says',
    );

    await openFeastTimeline(tester);
    // On a phone two or more clashes are a count, whose See them opens
    // every sentence in full; a tablet lists them beside the lanes.
    final clashCount = find.byKey(const ValueKey('feast-timeline-clash-count'));
    final countOnly = clashCount.evaluate().isNotEmpty;
    if (!countOnly) {
      expect(
        find.byKey(const ValueKey('feast-timeline-clashes')),
        findsOneWidget,
      );
    }
    expect(
      keyedCount('feast-clash-'),
      greaterThan(0),
      reason: 'the tasks the clashes name are edged in amber',
    );
    await shoot(tester, 'timeline-clashes');
    if (countOnly) {
      await tester.tap(find.text('See them'));
      await pumpUntilFound(tester, find.text('What still clashes'));
      await settleBriefly(tester);
      expect(
        find.byKey(const ValueKey('feast-timeline-clashes')),
        findsOneWidget,
      );
      await shoot(tester, 'timeline-clashes-sheet');
      await tester.tap(find.text('Close').last);
      await settleBriefly(tester);
    }
    await leaveFeastTimeline(tester);
    await tapBack(tester);
    await showOnWeek(tester, day, title);
    expect(again, findsNothing, reason: 'planned from what it is now');

    // ------------------------------------------------------------------
    // A second feast, being planned on Jun's phone.
    // ------------------------------------------------------------------
    final lunchId = await saveFeastOnServer(
      db,
      householdId: feast['household_id']! as String,
      weekStart: weekStart,
      dayOfWeek: dayIndex,
      draft: FeastDraft(
        name: 'Boxing Day lunch',
        mealSlot: 'Lunch',
        eatAt: 13 * 60,
        eaterIds: [adaId, junId],
        guests: 0,
        cooks: 1,
        dishes: [
          for (final d in dishes.take(2))
            FeastDishPick(recipeId: d.id, title: d.title, servingsBase: 4),
        ],
      ),
    );
    final lunchRun = await server.startElsewhere(
      FeastRunRequest(
        feastId: lunchId,
        fingerprint: 'planned-on-jun-phone',
        inputs: const {},
        dishes: [
          for (final (i, d) in dishes.take(2).indexed)
            (
              dish: 'd$i',
              title: d.title,
              recipeId: d.id,
              payload: const <String, Object?>{},
            ),
        ],
      ),
      by: junId,
      onDevice: 'jun-phone',
    );
    await stack.waitForSyncRoundTrip(tester);
    final lunch = find.byKey(ValueKey('feast-title-$lunchId'));
    await showOnWeek(tester, day, lunch);
    expect(
      find.byKey(ValueKey('feast-planning-$lunchId')),
      findsOneWidget,
      reason: 'the row says planning while the server plans it',
    );
    await shoot(tester, 'week-two-feasts');

    final asked = server.asked.length;
    await tester.tap(lunch);
    await pumpUntilFound(tester, find.textContaining('On Jun’s phone'));
    expect(server.asked, hasLength(asked), reason: 'nothing asked twice');
    await shoot(tester, 'planning-elsewhere');

    // ------------------------------------------------------------------
    // The key says no: the sentence, and nothing of the code behind it.
    // ------------------------------------------------------------------
    server.fail(
      lunchRun,
      'Your household’s Claude key is out of credit. '
      'Add credit in the Anthropic console.',
      code: 'no_credit',
    );
    await pumpUntilFound(tester, find.text('Couldn’t plan the feast.'));
    expect(find.textContaining('out of credit'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.textContaining('Failure'), findsNothing);
    await shoot(tester, 'planning-key-failed');
    await tapBack(tester);

    // ------------------------------------------------------------------
    // Delete the second feast from its form, with the undo toast.
    // ------------------------------------------------------------------
    await showOnWeek(tester, day, lunch);
    await tester.tap(find.byKey(ValueKey('feast-eaters-$lunchId')));
    await pumpUntilFound(tester, find.byKey(const ValueKey('feast-delete')));
    await shoot(tester, 'edit-delete');
    await _tapInForm(tester, find.byKey(const ValueKey('feast-delete')));
    await pumpUntilFound(
      tester,
      find.textContaining('Removed Boxing Day lunch from $day'),
    );
    await shoot(tester, 'week-feast-deleted-undo');
    await waitForDb(
      tester,
      () async =>
          (await db.getAll(
            'SELECT id FROM plan_entry WHERE feast_id = ? '
            'AND deleted_at IS NULL',
            [lunchId],
          )).isEmpty &&
          (await db.getAll(
            'SELECT id FROM feast WHERE id = ? AND deleted_at IS NOT NULL',
            [lunchId],
          )).isNotEmpty,
      'the second feast and its dishes taken off',
    );
    await pumpUntilGone(tester, find.text('Undo'));
    expect(
      await db.getAll(
        'SELECT id FROM plan_entry WHERE feast_id = ? AND deleted_at IS NULL',
        [feastId],
      ),
      hasLength(dishes.length),
      reason: 'the first feast keeps its dishes',
    );

    // ------------------------------------------------------------------
    // Next week, copied from this one: the feast comes as a feast, without
    // its plan, and the copy counts it as one meal.
    // ------------------------------------------------------------------
    final nextWeek = weekStart.add(const Duration(days: 7));
    await tester.tap(
      find
          .descendant(
            of: find.byType(WeekSwitcher),
            matching: find.byIcon(FLucideIcons.chevronRight),
          )
          .first,
    );
    await settleBriefly(tester);
    // The phone Week's list keeps its place across a switch of week when the
    // next week's rows come in without a loading frame between, so the empty
    // week's chip, at the top, may be scrolled past: find it either way.
    await pumpUntilFound(tester, find.textContaining('Next week'));
    if (isWide(tester)) {
      await pumpUntilFound(tester, find.text('copy last week'));
    } else {
      await scrollTo(tester, find.text('copy last week'));
    }
    await tester.tap(find.text('copy last week').first);
    final copyId = copiedFeastRowId(feastId, isoDate(nextWeek));
    await waitForDb(
      tester,
      () async =>
          (await db.getAll(
            'SELECT id FROM plan_entry WHERE feast_id = ? '
            'AND deleted_at IS NULL',
            [copyId],
          )).length ==
          dishes.length,
      'the feast copied into next week, with its dishes',
    );
    expect(
      await db.getOptional(
        'SELECT id FROM feast_plan WHERE feast_id = ? AND deleted_at IS NULL',
        [copyId],
      ),
      isNull,
      reason: 'the plan stays behind: the copy is planned again',
    );
    // The gravy's week edit stays behind, so the copy says what it made.
    await pumpUntilFound(tester, find.text('Copied 1 meal from last week'));
    await shoot(tester, 'week-copied-notice');
    final copied = find.byKey(ValueKey('feast-title-$copyId'));
    await showOnWeek(tester, day, copied);
    expect(
      find.byKey(ValueKey('feast-not-planned-$copyId')),
      findsOneWidget,
      reason: 'the copy comes without its plan, and says so',
    );
    await shoot(tester, 'week-copied-feast');
    await stack.waitForSyncRoundTrip(tester);

    // ------------------------------------------------------------------
    // Account with a second home: Jun adds Oak Road and moves there. Ada's
    // home is the open card, his has *Move here*; under *Every home* the
    // usual portions are −/+ rows, Jun away, and Ada's typed as 2/3.
    // ------------------------------------------------------------------
    await stack.addHomeAsPartner('Oak Road');
    await stack.waitForSyncRoundTrip(tester);
    await openAccount(tester);
    await pumpUntilFound(tester, find.text('Move here'));
    await settleBriefly(tester);
    await shoot(tester, 'account-homes');
    final adaRow = find.byKey(ValueKey('portion-$adaId'));
    await scrollTo(tester, adaRow);
    await pumpUntilFound(
      tester,
      find.text('away · not on new meals until they move here'),
    );
    await settleBriefly(tester);
    await shoot(tester, 'account-every-home');
    await tester.tap(find.descendant(of: adaRow, matching: find.text('×1')));
    await settleBriefly(tester);
    final portionField = find.byKey(ValueKey('portion-field-$adaId'));
    await pumpUntilFound(tester, portionField);
    await tester.enterText(fieldIn(portionField), '2/3');
    await settleBriefly(tester);
    await shoot(tester, 'account-portion-typing');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleBriefly(tester);
    await waitForDb(tester, () async {
      final row = await db.getOptional(
        'SELECT portion_factor FROM household_member WHERE id = ?',
        [adaId],
      );
      final factor = (row?['portion_factor'] as num?)?.toDouble();
      return factor != null && (factor - 2 / 3).abs() < 1e-9;
    }, "Ada's usual portion, typed as 2/3");
    await shoot(tester, 'account-portion-typed');
    // The server keeps it as typed (0066), so it comes back down two thirds,
    // not a two-place cut of them.
    await stack.waitForSyncRoundTrip(tester);
    final synced = await db.get(
      'SELECT portion_factor FROM household_member WHERE id = ?',
      [adaId],
    );
    expect(
      ((synced['portion_factor']! as num).toDouble() - 2 / 3).abs(),
      lessThan(1e-9),
      reason: 'a typed portion survives the round trip as typed',
    );
  });
}

/// The form's button, as it reads now.
String? _submitLabel(WidgetTester tester) {
  final label = find.descendant(
    of: find.byKey(const ValueKey('feast-submit')),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(label.first).data;
}

bool _submitEnabled(WidgetTester tester) =>
    tester
        .widget<FButton>(find.byKey(const ValueKey('feast-submit')))
        .onPress !=
    null;

/// Taps [finder] in the open sheet or dialog: brought into its scroll first.
Future<void> _tapInForm(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await settleBriefly(tester);
  await tester.tap(finder.first);
  await settleBriefly(tester);
}

/// The [icon] button on the kitchen row keyed [row].
Finder _step(String row, IconData icon) =>
    find.descendant(of: find.byKey(ValueKey(row)), matching: find.byIcon(icon));

/// The live feast row named [name], once it is in the local database.
Future<Map<String, Object?>> _feastNamed(
  WidgetTester tester,
  SmokeStack stack,
  String name,
) async {
  Map<String, Object?>? row;
  await waitForDb(tester, () async {
    row = await stack.db.getOptional(
      'SELECT * FROM feast WHERE name = ? AND deleted_at IS NULL',
      [name],
    );
    return row != null;
  }, 'the feast "$name"');
  return row!;
}

Future<Map<String, Object?>> _planRow(PowerSyncDatabase db, String feastId) =>
    db.get('SELECT * FROM feast_plan WHERE id = ?', [feastPlanRowId(feastId)]);

List<Object?> _jsonList(Object? text) =>
    text == null ? const [] : jsonDecode(text as String) as List<Object?>;

/// What this phone calls itself to the server.
const _thisPhone = 'ada-phone';

/// The run the app asked [server] for on [feastId], once it has: the first
/// asked after [after] runs.
Future<String> _askedFor(
  WidgetTester tester,
  SmokeFeastServer server,
  String feastId, {
  int after = 0,
}) async {
  await _pumpUntil(
    tester,
    () => server.asked
        .skip(after)
        .any((id) => server.requestOf(id).feastId == feastId),
  );
  return server.asked
      .skip(after)
      .firstWhere((id) => server.requestOf(id).feastId == feastId);
}
