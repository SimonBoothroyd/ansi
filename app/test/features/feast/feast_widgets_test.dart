/// The feast's screens: its row on the Week, the form's button and its
/// save, and Claude's question. The home's kitchen is `home_kitchen_test.dart`.
library;

import 'package:ansi/core/theme/ansi_tokens.dart';
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_repository.dart';
import 'package:ansi/features/feast/domain/feast_run.dart'
    show FeastRunStatus, FeastUnreachable;
import 'package:ansi/features/feast/domain/feast_saver.dart';
import 'package:ansi/features/feast/presentation/feast_form_sheet.dart';
import 'package:ansi/features/feast/presentation/feast_planning_controller.dart';
import 'package:ansi/features/feast/presentation/feast_question_sheet.dart';
import 'package:ansi/features/feast/presentation/feast_view_models.dart';
import 'package:ansi/features/feast/presentation/feast_week_row.dart';
import 'package:ansi/features/planning/domain/planning.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
// Riverpod 3 keeps `Override` in the misc barrel.
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/forui_semantics.dart';
import '../../helpers/pump_app.dart';
import 'feast_kitchen.dart';

const _members = [
  Member(id: 'm-ada', displayName: 'Ada'),
  Member(id: 'm-jun', displayName: 'Jun'),
];

Feast _feast({int day = 4}) => Feast(
  id: 'f-1',
  weekStart: DateTime(2026, 12, 21),
  dayOfWeek: day,
  mealSlot: 'Dinner',
  name: 'Christmas dinner',
  eatAt: 14 * 60,
  eaterIds: const ['m-ada', 'm-jun'],
  guests: 2,
  cooks: 1,
  dishes: const [
    FeastMeal(
      entryId: 'e-1',
      recipeId: 'r-roast',
      title: 'Nut Roast',
      servingsBase: 6,
    ),
    FeastMeal(
      entryId: 'e-2',
      recipeId: 'r-gravy',
      title: 'Gravy',
      servingsBase: 4,
    ),
  ],
);

List<Override> _rowOverrides(
  Feast feast,
  FeastStanding? standing, {
  DateTime? today,
}) => [
  feastByIdProvider(feast.id).overrideWith((ref) => Stream.value(feast)),
  feastStandingProvider(feast.id).overrideWith((ref) => standing),
  feastPlanRecordProvider(feast.id).overrideWith((ref) => Stream.value(null)),
  todayProvider.overrideWithBuild(
    (ref, notifier) => today ?? DateTime(2026, 12, 20),
  ),
];

/// A phone's width with room for the whole form.
void tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.reset);
}

void main() {
  group('the Week row', () {
    Future<void> pumpRow(
      WidgetTester tester,
      FeastStanding? standing, {
      DateTime? today,
    }) async {
      await tester.pumpAnsiApp(
        const Material(
          child: FeastWeekRow(feastId: 'f-1', roster: _members),
        ),
        overrides: _rowOverrides(_feast(), standing, today: today),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('one row: the title with its utensils, no dishes', (
      tester,
    ) async {
      await pumpRow(tester, FeastStanding.planned);
      expect(find.text('Christmas dinner'), findsOneWidget);
      expect(find.byIcon(FLucideIcons.utensils), findsOneWidget);
      expect(find.text('Nut Roast'), findsNothing);
      expect(find.text('plan again'), findsNothing);
    });

    testWidgets('plan again shows only for a change made elsewhere', (
      tester,
    ) async {
      await pumpRow(tester, FeastStanding.changedElsewhere);
      expect(find.text('plan again'), findsOneWidget);
    });

    testWidgets('while the server plans, the row says planning, in grey', (
      tester,
    ) async {
      await pumpRow(tester, FeastStanding.planning);
      final mark = find.text('planning');
      expect(mark, findsOneWidget);
      expect(tester.widget<Text>(mark).style?.color, AnsiColors.muted);
      expect(find.text('plan again'), findsNothing);
      expect(find.text('not planned'), findsNothing);
    });

    testWidgets('while Claude waits on a cook, it says a question, in amber', (
      tester,
    ) async {
      await pumpRow(tester, FeastStanding.asking);
      final mark = find.text('a question');
      expect(mark, findsOneWidget);
      expect(tester.widget<Text>(mark).style?.color, AnsiColors.cautionInk);
      expect(find.text('planning'), findsNothing);
    });

    testWidgets('a feast with no plan yet says so, in grey, where plan '
        'again sits', (tester) async {
      await pumpRow(tester, FeastStanding.unplanned);
      final mark = find.text('not planned');
      expect(mark, findsOneWidget);
      expect(find.text('plan again'), findsNothing);
      expect(tester.widget<Text>(mark).style?.color, AnsiColors.muted);
      expect(
        tester.getTopLeft(mark).dy,
        greaterThan(tester.getBottomLeft(find.text('Christmas dinner')).dy),
        reason: 'under the title, as plan again is',
      );
    });

    testWidgets('a planned feast has no not-planned mark', (tester) async {
      for (final standing in [
        FeastStanding.planned,
        FeastStanding.changedElsewhere,
        FeastStanding.planning,
        FeastStanding.asking,
      ]) {
        await pumpRow(tester, standing);
        expect(find.text('not planned'), findsNothing, reason: '$standing');
      }
    });

    testWidgets('a day gone by never shows the mark', (tester) async {
      await pumpRow(
        tester,
        FeastStanding.changedElsewhere,
        today: DateTime(2027, 1, 5),
      );
      expect(find.text('plan again'), findsNothing);
    });

    testWidgets('nor the not-planned mark', (tester) async {
      await pumpRow(
        tester,
        FeastStanding.unplanned,
        today: DateTime(2027, 1, 5),
      );
      expect(find.text('not planned'), findsNothing);
    });

    testWidgets('a day gone by says nothing of planning', (tester) async {
      await pumpRow(tester, FeastStanding.asking, today: DateTime(2027, 1, 5));
      expect(find.text('a question'), findsNothing);
    });

    test('the title goes to the right place, and only *not planned* is a '
        'Plan tap', () {
      ({String location, FeastPlanIntent? intent}) go(
        FeastStanding? s, {
        bool past = false,
      }) => feastTitleRoute(feastId: 'f-1', standing: s, past: past);
      expect(go(FeastStanding.unplanned), (
        location: '/feasts/f-1/planning',
        intent: FeastPlanIntent.plan,
      ));
      expect(go(FeastStanding.planned).location, '/feasts/f-1');
      expect(go(FeastStanding.changedElsewhere).location, '/feasts/f-1');
      // On any device of the home: the server plans it; opening only reads.
      expect(go(FeastStanding.planning), (
        location: '/feasts/f-1/planning',
        intent: FeastPlanIntent.show,
      ));
      expect(go(FeastStanding.asking).intent, FeastPlanIntent.show);
      // Still loading here: read, never start.
      expect(go(null).intent, FeastPlanIntent.show);
      expect(go(FeastStanding.unplanned, past: true).location, '/feasts/f-1');
    });
  });

  group('the form', () {
    late _Saver saver;
    late _Planning planning;

    Future<void> pumpEdit(
      WidgetTester tester, {
      required bool planned,
      FeastLive live = FeastLive.none,
    }) async {
      saver = _Saver();
      planning = _Planning(
        FeastPlanningTimings(
          const FeastPlanningFacts(name: 'Christmas dinner', dishes: 2),
          since: DateTime(2026, 12, 20, 11),
          answers: const [],
        ),
      );
      filterForuiSemanticsAssertions();
      tall(tester);
      final feast = _feast();
      await tester.pumpAnsiApp(
        Material(
          child: SingleChildScrollView(
            child: FeastFormSheet(
              weekStart: feast.weekStart,
              dayOfWeek: feast.dayOfWeek,
              initial: feast.toDraft(),
              feast: feast,
            ),
          ),
        ),
        overrides: [
          membersProvider.overrideWith((ref) => Stream.value(_members)),
          feastSaverProvider.overrideWithValue(saver),
          feastRepositoryProvider.overrideWithValue(FeastKitchen(live)),
          feastPlanningControllerProvider.overrideWith(() => planning),
          feastPlanRecordProvider(feast.id).overrideWith(
            (ref) => Stream.value(
              planned
                  ? const FeastPlanRecord(
                      feastId: 'f-1',
                      plan: {'tasks': <Object?>[]},
                      fingerprint: 'x',
                    )
                  : null,
            ),
          ),
        ],
      );
      await tester.pump();
      await tester.pump();
    }

    String button(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('feast-submit')),
            matching: find.byType(Text),
          ),
        )
        .data!;

    testWidgets('the name alone is Done; a guest more is Plan again', (
      tester,
    ) async {
      tall(tester);
      await pumpEdit(tester, planned: true);
      expect(button(tester), 'Done');
      await tester.enterText(
        find.byKey(const ValueKey('feast-name')),
        'Xmas dinner',
      );
      await tester.pump();
      expect(button(tester), 'Done');
      await tester.tap(find.byKey(const ValueKey('feast-guests-more')));
      await tester.pump();
      expect(button(tester), 'Plan again');
      expect(find.text('Every dish is made for 5.'), findsOneWidget);
      expect(find.text('Delete the feast'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('Cooks is a count from 1 to 4, and a change plans again', (
      tester,
    ) async {
      tall(tester);
      await pumpEdit(tester, planned: true);
      String cooks() =>
          tester.widget<Text>(find.byKey(const ValueKey('feast-cooks'))).data!;
      bool enabled(String key) =>
          tester.widget<FButton>(find.byKey(ValueKey(key))).onPress != null;
      expect(find.text('Cooks'), findsOneWidget);
      expect(find.text('Who’s cooking'), findsNothing);
      expect(find.text('Someone else…'), findsNothing);
      expect(cooks(), '1');
      expect(enabled('feast-cooks-less'), isFalse);
      expect(button(tester), 'Done');
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const ValueKey('feast-cooks-more')));
        await tester.pump();
      }
      expect(cooks(), '4');
      expect(enabled('feast-cooks-more'), isFalse);
      expect(button(tester), 'Plan again');
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('feast-cooks-less')));
        await tester.pump();
      }
      expect(cooks(), '1');
      expect(button(tester), 'Done');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a feast with no plan yet reads Plan the feast', (
      tester,
    ) async {
      tall(tester);
      await pumpEdit(tester, planned: false);
      expect(button(tester), 'Plan the feast');
    });

    // A name change alone is *Done*: a yes closes the form and opens
    // nothing else.
    Future<void> saveRenamed(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const ValueKey('feast-name')),
        'Xmas dinner',
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('feast-submit')));
      await tester.tap(find.byKey(const ValueKey('feast-submit')));
      await tester.pump(const Duration(milliseconds: 200));
    }

    Future<void> saveAGuestMore(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('feast-guests-more')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('feast-submit')));
      await tester.tap(find.byKey(const ValueKey('feast-submit')));
      await tester.pump(const Duration(milliseconds: 200));
    }

    String guests(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('feast-guests'))).data!;

    testWidgets('Save sends the form to the server, as it stands', (
      tester,
    ) async {
      await pumpEdit(tester, planned: true);
      await saveRenamed(tester);
      expect(saver.saved, hasLength(1));
      final sent = saver.saved.single;
      expect(sent.feastId, 'f-1');
      expect(sent.dayOfWeek, 4);
      expect(sent.draft.name, 'Xmas dinner');
      expect(find.byKey(const ValueKey('feast-save-refused')), findsNothing);
    });

    testWidgets('a save Ansi could not send stays on the form, with the '
        'edits, and says so under the button', (tester) async {
      await pumpEdit(tester, planned: true);
      saver.fails = const FeastUnreachable('offline');
      await saveRenamed(tester);
      expect(
        find.text('Couldn’t reach Ansi. Your edits are still here.'),
        findsOneWidget,
      );
      expect(find.text('Xmas dinner'), findsOneWidget);
      expect(find.byKey(const ValueKey('feast-form-locked')), findsNothing);
      // Saving again sends the same edits, under the same id.
      saver.fails = null;
      await tester.tap(find.byKey(const ValueKey('feast-submit')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(saver.saved.map((s) => s.draft.name), [
        'Xmas dinner',
        'Xmas dinner',
      ]);
      expect(saver.saved.map((s) => s.feastId).toSet(), {'f-1'});
      expect(find.byKey(const ValueKey('feast-save-refused')), findsNothing);
    });

    testWidgets('a save refused because Claude is planning says why, keeps '
        'the edits and offers Stop planning', (tester) async {
      await pumpEdit(tester, planned: true);
      saver.fails = const FeastSaveRefused(FeastSaveRefusal.planning);
      await saveAGuestMore(tester);
      expect(
        find.text(
          'Claude is planning this feast, so it wasn’t saved. Your edits are '
          'still here.',
        ),
        findsOneWidget,
      );
      expect(guests(tester), '3');
      expect(find.byKey(const ValueKey('feast-form-locked')), findsOneWidget);
      expect(planning.calls.opened, isTrue, reason: 'it reads the server');
      expect(find.byKey(const ValueKey('feast-door-stop')), findsOneWidget);
    });

    testWidgets('a plan the kitchen has changed asks before a new one '
        'replaces it', (tester) async {
      await pumpEdit(
        tester,
        planned: true,
        live: FeastLive(
          edits: [FeastEdit(id: 'e', at: DateTime(2026, 12, 24, 9))],
        ),
      );
      await saveAGuestMore(tester);
      expect(find.text('Plan it again?'), findsOneWidget);
      expect(saver.saved, isEmpty);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(saver.saved, isEmpty);
      expect(guests(tester), '3', reason: 'the form is as it was');
    });

    testWidgets('a new feast keeps its id across a save tried again', (
      tester,
    ) async {
      filterForuiSemanticsAssertions();
      tall(tester);
      final saver = _Saver()..fails = const FeastUnreachable('offline');
      await tester.pumpAnsiApp(
        Material(
          child: SingleChildScrollView(
            child: FeastFormSheet(
              weekStart: DateTime(2026, 12, 21),
              dayOfWeek: 4,
              initial: _feast().toDraft(),
            ),
          ),
        ),
        overrides: [
          membersProvider.overrideWith((ref) => Stream.value(_members)),
          feastSaverProvider.overrideWithValue(saver),
        ],
      );
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.ensureVisible(find.byKey(const ValueKey('feast-submit')));
        await tester.tap(find.byKey(const ValueKey('feast-submit')));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(saver.saved, hasLength(2));
      expect(saver.saved.map((s) => s.feastId).toSet(), hasLength(1));
      expect(saver.saved.first.feastId, isNot('f-1'));
      expect(
        find.text('Couldn’t reach Ansi. Your edits are still here.'),
        findsOneWidget,
      );
    });

    testWidgets('a save of a feast taken off the Week says so', (tester) async {
      await pumpEdit(tester, planned: true);
      saver.fails = const FeastSaveRefused(FeastSaveRefusal.gone);
      await saveAGuestMore(tester);
      expect(
        find.text('This feast isn’t on the Week any more.'),
        findsOneWidget,
      );
    });
  });

  group('while Claude is planning', () {
    const facts = FeastPlanningFacts(name: 'Christmas dinner', dishes: 2);
    final going = FeastPlanningTimings(
      facts,
      since: DateTime(2026, 12, 20, 11),
      answers: const [],
    );

    Future<_Planning> pumpLocked(WidgetTester tester) async {
      filterForuiSemanticsAssertions();
      tall(tester);
      final feast = _feast();
      final planning = _Planning(going);
      await tester.pumpAnsiApp(
        Material(
          child: SingleChildScrollView(
            child: FeastFormSheet(
              weekStart: feast.weekStart,
              dayOfWeek: feast.dayOfWeek,
              initial: feast.toDraft(),
              feast: feast,
            ),
          ),
        ),
        overrides: [
          membersProvider.overrideWith((ref) => Stream.value(_members)),
          feastPlanRecordProvider(
            feast.id,
          ).overrideWith((ref) => Stream.value(null)),
          feastRunBadgeProvider(
            feast.id,
          ).overrideWith((ref) => Stream.value(FeastRunStatus.planning)),
          feastPlanningControllerProvider.overrideWith(() => planning),
        ],
      );
      await tester.pump();
      await tester.pump();
      return planning;
    }

    testWidgets('the form opens read-only with *Stop planning*, and unlocks '
        'in place once the server says it stopped', (tester) async {
      final planning = await pumpLocked(tester);
      expect(find.byKey(const ValueKey('feast-form-locked')), findsOneWidget);
      expect(
        find.text('Claude is planning this feast. Stop planning to change it.'),
        findsOneWidget,
      );
      expect(
        planning.calls.opened,
        isTrue,
        reason: 'the form reads the server',
      );
      // The guests stepper is under the lock.
      final guests = find.byKey(const ValueKey('feast-guests-more'));
      expect(
        find
            .ancestor(of: guests, matching: find.byType(IgnorePointer))
            .evaluate()
            .any((e) => (e.widget as IgnorePointer).ignoring),
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('feast-door-stop')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(planning.calls.stops, 1);
      planning.show(const FeastPlanningStopped(facts, spentUsd: 0.57));
      await tester.pump();
      expect(find.byKey(const ValueKey('feast-form-locked')), findsNothing);
    });

    testWidgets('Delete the feast waits, greyed, until planning stops', (
      tester,
    ) async {
      final planning = await pumpLocked(tester);
      FButton delete() =>
          tester.widget<FButton>(find.byKey(const ValueKey('feast-delete')));
      expect(delete().onPress, isNull);
      planning.show(const FeastPlanningStopped(facts, spentUsd: 0.57));
      await tester.pump();
      expect(delete().onPress, isNotNull);
    });
  });

  group('Claude’s question', () {
    const question = FeastQuestion(
      toolUseId: 'tu-1',
      topic: 'oven',
      question: 'One oven, four temperatures. What do you want to do?',
      options: [
        (
          label: 'All at 200°',
          description: 'Everything goes in together.',
          lines: [],
        ),
        (
          label: 'One after another',
          description: 'Each at its own.',
          lines: [],
        ),
      ],
    );

    late _Planning planning;

    Future<List<String?>> open(
      WidgetTester tester, {
      FeastQuestion shown = question,
      FeastPlanningState initial = const FeastPlanningOpening(),
    }) async {
      filterForuiSemanticsAssertions();
      planning = _Planning(initial);
      final closed = <String?>[];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Center(
              child: FButton(
                onPress: () async => closed.add(
                  switch (await showFeastQuestionSheet(context, 'f-1', shown)) {
                    FeastStopPressed() => 'stop',
                    null => null,
                  },
                ),
                child: const Text('ask'),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feastPlanningControllerProvider.overrideWith(() => planning),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => FTheme(
              data: FThemes.neutral.light.touch,
              child: FToaster(child: child!),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      return closed;
    }

    testWidgets('a tap on an answer sends it, with no OK, and says '
        '*Sending…* until the server has it', (tester) async {
      await open(tester);
      expect(find.text('The oven'), findsOneWidget);
      expect(find.text('Everything goes in together.'), findsOneWidget);
      await tester.tap(find.text('All at 200°'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(planning.answers, ['All at 200°']);
      expect(find.text('Sending…'), findsOneWidget);
      // Another tap while it is with the server sends nothing.
      await tester.tap(find.text('One after another'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(planning.answers, ['All at 200°']);
    });

    testWidgets('a send that failed keeps the sheet and the answer, says '
        'so, and Send sends it again', (tester) async {
      final closed = await open(tester);
      planning.calls.fail = true;
      await tester.tap(find.text('All at 200°'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.text('Couldn’t reach Ansi. Your answer is still here.'),
        findsOneWidget,
      );
      expect(find.text('The oven'), findsOneWidget, reason: 'still open');
      expect(closed, isEmpty);
      // The answer is still the chosen one.
      final card = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('All at 200°'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((card.decoration! as BoxDecoration).color, AnsiColors.herbSoft);
      planning.calls.fail = false;
      await tester.tap(find.byKey(const ValueKey('feast-answer-send')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(planning.answers, ['All at 200°', 'All at 200°']);
      expect(planning.replyIds.toSet(), hasLength(1));
      expect(find.byKey(const ValueKey('feast-answer-send')), findsNothing);
    });

    const whole = FeastQuestion(
      toolUseId: 'tu-2',
      topic: 'oven',
      when: '12:50–14:00',
      question: 'One oven, four temperatures. Which plan for the oven?',
      options: [
        (
          label: 'All at 200°',
          description: 'Oven on 200° at 12:40 and left there.',
          lines: [
            'Nut roast · 12:50–13:50 · 200° for 60 min, foil on',
            'Roasties · 13:00–14:00 · their own 200°',
          ],
        ),
        (label: 'Up to 220° at 13:50', description: 'Turn it up.', lines: []),
      ],
    );

    testWidgets('a whole-plan question says its stretch and a line per '
        'dish', (tester) async {
      await open(tester, shown: whole);
      expect(find.text('12:50 to 14:00'), findsOneWidget);
      expect(find.text('Nut roast'), findsOneWidget);
      expect(find.text('12:50–13:50'), findsOneWidget);
      expect(find.text('200° for 60 min, foil on'), findsOneWidget);
      expect(find.text('their own 200°'), findsOneWidget);
      expect(find.byKey(const ValueKey('feast-settled')), findsNothing);
      // A tap anywhere on the plan sends its label.
      await tester.tap(find.text('their own 200°'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(planning.answers, ['All at 200°']);
    });

    testWidgets('a later question shows what the earlier answers settled', (
      tester,
    ) async {
      await open(
        tester,
        shown: whole,
        initial: FeastPlanningTimings(
          const FeastPlanningFacts(name: 'Christmas dinner', dishes: 6),
          since: DateTime(2026, 12, 25, 9),
          answers: const [
            FeastAnswerRow(
              topic: 'hands',
              when: '11:15–11:45',
              answer: 'Onions first, on their own',
              who: 'you chose',
            ),
          ],
          question: whole,
        ),
      );
      expect(find.byKey(const ValueKey('feast-settled')), findsOneWidget);
      expect(find.text('Onions first, on their own'), findsOneWidget);
      expect(find.text('Hands · 11:15 to 11:45 · you chose'), findsOneWidget);
    });

    testWidgets('Something else is typed and sent', (tester) async {
      await open(tester);
      await tester.tap(find.text('Something else'));
      await tester.pumpAndSettle();
      expect(find.text('Say what you’d do'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('feast-other')),
        'Roast first, the rest after',
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const ValueKey('feast-other-send')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(planning.answers, ['Roast first, the rest after']);
    });

    testWidgets('Later shuts the sheet with no answer', (tester) async {
      final closed = await open(tester);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(closed, [null]);
      expect(planning.answers, isEmpty);
    });

    testWidgets('Stop planning is on the sheet too', (tester) async {
      final closed = await open(tester);
      await tester.tap(find.byKey(const ValueKey('feast-question-stop')));
      await tester.pumpAndSettle();
      expect(closed, ['stop']);
    });
  });
}

/// The planning controller, played: an answer is sending until the test
/// says how it went, and the state is what the test shows.
class _Planning extends FeastPlanningController {
  _Planning([this.initial = const FeastPlanningOpening()]);

  final FeastPlanningState initial;
  final answers = <String>[];
  final replyIds = <String>[];
  final calls = _Calls();

  @override
  FeastPlanningScreen build(String feastId) => FeastPlanningScreen(initial);

  @override
  Future<void> open([FeastPlanIntent intent = FeastPlanIntent.show]) async =>
      calls.opened = true;

  @override
  Future<void> stop() async => calls.stops++;

  void show(FeastPlanningState next) => state = FeastPlanningScreen(next);

  @override
  Future<void> answer(String text) async {
    if (!state.canSend) return;
    answers.add(text);
    final id = state.send?.replyId ?? 'reply-1';
    replyIds.add(id);
    state = FeastPlanningScreen(
      state.state,
      send: FeastSend(
        kind: FeastReplyKind.answer,
        replyId: id,
        sending: !calls.fail,
        label: text,
      ),
    );
  }
}

/// What the played controller was asked, and whether its sends fail.
class _Calls {
  bool fail = false;
  bool opened = false;
  int stops = 0;
}

/// The server's save, played: it keeps what it was sent and fails with
/// [fails] when set.
class _Saver implements FeastSaver {
  final saved =
      <
        ({String feastId, DateTime weekStart, int dayOfWeek, FeastDraft draft})
      >[];
  Exception? fails;

  @override
  Future<void> save({
    required String feastId,
    required DateTime weekStart,
    required int dayOfWeek,
    required FeastDraft draft,
  }) async {
    saved.add((
      feastId: feastId,
      weekStart: weekStart,
      dayOfWeek: dayOfWeek,
      draft: draft,
    ));
    if (fails case final e?) throw e;
  }
}
