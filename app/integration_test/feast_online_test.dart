/// Sim smoke — FEAST ONLINE: planning is read from the server, never decided
/// from what has synced, with a screenshot of each screen on the way
/// (`make test-sim FILE=feast_online SHOTS=<dir>` keeps them).
///
/// Three cases, on one feast seeded through the app's own repositories:
///
/// - **A cold open.** Another phone's run waits on a question and nothing
///   about it has reached this phone, so the Week row reads *not planned*.
///   Its title opens planning, which reads the server, shows the question,
///   and starts nothing.
/// - **Offline, then back.** The network goes under the planning page: the
///   grey *Reconnecting* strip, then the amber *Offline*, then back, the
///   run's newer question read and shown, the strip gone.
/// - **The doors while Claude plans.** The feast's form opens locked with
///   *Stop planning*. And a delete made before this phone heard of a run
///   (the real one, started through the database's own `feast_plan_start`)
///   is refused by the server's edit guard: the banner names the feast, and
///   the feast comes back.
///
/// The `feast-plan` server is played as in the feast smoke
/// (`support/feast_server.dart`): no smoke may call Claude. The edit guard
/// is real, so the stack must be at migration 0071 or later.
library;

import 'package:ansi/core/week_shape.dart';
import 'package:ansi/features/account/data/household_providers.dart'
    show claudeKeyProvider;
import 'package:ansi/features/account/domain/claude_key_repository.dart'
    show ClaudeKey, ClaudeKeyState;
import 'package:ansi/features/feast/data/feast_providers.dart';
import 'package:ansi/features/feast/data/feast_repository_impl.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:ansi/features/feast/domain/home_kitchen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FLucideIcons;
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:uuid/uuid.dart';

import '../test/helpers/fake_timer_platform.dart';
import 'support/drive.dart';
import 'support/feast.dart';
import 'support/feast_server.dart';
import 'support/shots.dart';
import 'support/stack.dart';

const _thisPhone = 'ada-phone';
const _name = 'Boxing Day lunch';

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late SmokeStack stack;

  setUpAll(() async => stack = await SmokeStack.start());
  tearDownAll(() => stack.dispose());

  testWidgets('feast online: a cold open reads, offline and back, the doors '
      'while Claude plans', (tester) async {
    ignoreForuiSemanticsAssertion();
    final db = stack.db;
    final server = SmokeFeastServer(
      db,
      householdId: stack.householdId,
      device: _thisPhone,
      holdsMinutes: 60,
    );
    addTearDown(server.dispose);
    await stack.openLibrary(
      tester,
      overrides: [
        claudeKeyProvider.overrideWithValue(
          const ClaudeKey(state: ClaudeKeyState.set),
        ),
        feastRunRepositoryProvider.overrideWithValue(server),
        feastDeviceProvider.overrideWith((ref) async => _thisPhone),
        ...timerOverrides(platform: FakeTimerPlatform()),
      ],
    );

    // ------------------------------------------------------------------
    // The feast, its dishes and the kitchen, through the app's own
    // repositories, on the week's last day so it is never gone by.
    // ------------------------------------------------------------------
    final dishes = await seedFeastRecipes(db, householdId: stack.householdId);
    final members = await db.getAll(
      'SELECT id FROM household_member ORDER BY sort_order',
    );
    final adaId = members.first['id'] as String;
    final junId = members.last['id'] as String;
    server.memberId = adaId;
    await SqliteHomeKitchenRepository(
      db,
      householdId: stack.householdId,
    ).setKitchen(HomeKitchen.firstGuess);
    const dayIndex = 6;
    final day = WeekShape.monday.labelFull(dayIndex);
    final feastId =
        await SqliteFeastRepository(
          db,
          householdId: stack.householdId,
        ).createFeast(
          weekStart: WeekShape.monday.weekStartOf(DateTime.now()),
          dayOfWeek: dayIndex,
          draft: FeastDraft(
            name: _name,
            mealSlot: 'Dinner',
            eatAt: 14 * 60,
            eaterIds: [adaId],
            guests: 2,
            cooks: 2,
            dishes: [
              for (final d in dishes)
                FeastDishPick(recipeId: d.id, title: d.title, servingsBase: 4),
            ],
          ),
        );
    await stack.waitForSyncRoundTrip(tester);

    // ------------------------------------------------------------------
    // A cold open: Jun's run asks a question; nothing of it is here.
    // ------------------------------------------------------------------
    server.badgeArrived = false;
    final request = FeastRunRequest(
      feastId: feastId,
      fingerprint: 'a' * 64,
      inputs: {'dishes': dishes.length},
      dishes: [
        for (final (i, d) in dishes.indexed)
          (dish: 'd$i', title: d.title, recipeId: d.id, payload: const {}),
      ],
    );
    final run = await server.startElsewhere(
      request,
      by: junId,
      onDevice: 'jun-phone',
    );
    server
      ..timings(run)
      ..ask(run, 'q1', _ovenQuestion);
    final startsBefore = server.starts.length;

    await tapTab(tester, FLucideIcons.calendarDays);
    final title = find.byKey(ValueKey('feast-title-$feastId'));
    await showOnWeek(tester, day, title);
    expect(
      find.byKey(ValueKey('feast-not-planned-$feastId')),
      findsOneWidget,
      reason: 'all this phone has to go on reads not planned',
    );
    // No network at first: it says so, and starts nothing.
    server.unreachable = true;
    await tester.tap(title);
    await pumpUntilFound(
      tester,
      find.text('Can’t reach Ansi.'),
      timeout: const Duration(seconds: 20),
    );
    await settleBriefly(tester);
    await shoot(tester, 'online-cant-reach');
    expect(server.starts, hasLength(startsBefore));
    server.unreachable = false;
    await tester.tap(find.byKey(const ValueKey('feast-try-now')));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('feast-option-0')),
      timeout: const Duration(seconds: 20),
    );
    await settleBriefly(tester);
    await shoot(tester, 'online-cold-open-question');
    expect(
      server.starts,
      hasLength(startsBefore),
      reason: 'opening reads; it never starts a run',
    );
    await tester.tap(find.byKey(const ValueKey('feast-option-0')));
    await pumpUntilFound(
      tester,
      find.text('Stuffing in the second oven · you chose'),
    );
    expect(server.replies.single.toolUseId, 'q1');
    await settleBriefly(tester);

    // ------------------------------------------------------------------
    // Offline under the planning page, then back.
    // ------------------------------------------------------------------
    server.unreachable = true;
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('server-strip-grey')),
      timeout: const Duration(seconds: 15),
    );
    expect(find.textContaining('Reconnecting to Ansi'), findsOneWidget);
    await shoot(tester, 'online-strip-reconnecting');
    // The run moves on meanwhile; nothing of it reaches the phone.
    server.ask(run, 'q2', _timingQuestion);
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('server-strip-amber')),
      timeout: const Duration(seconds: 45),
    );
    expect(find.textContaining('Offline · as of'), findsOneWidget);
    expect(find.byKey(const ValueKey('feast-option-0')), findsNothing);
    await shoot(tester, 'online-strip-offline');

    server.unreachable = false;
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('feast-something-else')),
      timeout: const Duration(seconds: 20),
    );
    expect(find.byKey(const ValueKey('server-strip-grey')), findsNothing);
    expect(find.byKey(const ValueKey('server-strip-amber')), findsNothing);
    await shoot(tester, 'online-back-question');
    await tester.tap(find.text('Later'));
    await settleBriefly(tester);
    // *Later* leaves planning for the Week; the run carries on.
    expect(title, findsOneWidget);

    // ------------------------------------------------------------------
    // The form while Claude plans: locked, with Stop planning.
    // ------------------------------------------------------------------
    server.badgeArrived = true;
    await showOnWeek(tester, day, title);
    await tester.tap(find.byKey(ValueKey('feast-eaters-$feastId')));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('feast-form-locked')),
      timeout: const Duration(seconds: 15),
    );
    expect(
      find.text('Claude is planning this feast. Stop planning to change it.'),
      findsOneWidget,
    );
    await settleBriefly(tester);
    await shoot(tester, 'online-form-locked');
    // Stopped, it unlocks where it is.
    await tester.ensureVisible(find.byKey(const ValueKey('feast-door-stop')));
    await tester.tap(find.byKey(const ValueKey('feast-door-stop')));
    await pumpUntilGone(
      tester,
      find.byKey(const ValueKey('feast-form-locked')),
      timeout: const Duration(seconds: 20),
    );
    expect(server.latestOf(feastId)?.status, FeastRunStatus.stopped);
    await settleBriefly(tester);
    await shoot(tester, 'online-form-unlocked');
    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await settleBriefly(tester);

    // ------------------------------------------------------------------
    // A change the server refuses: the real database has a run going that
    // this phone has not heard of, and the delete is turned back.
    // ------------------------------------------------------------------
    // The stand-in's run stopped, so nothing here says Claude is planning.
    final started = await Supabase.instance.client.rpc<Object?>(
      'feast_plan_start',
      params: {
        'p_feast': feastId,
        'p_run': const Uuid().v4(),
        'p_mode': 'plan',
        'p_fingerprint': 'b' * 64,
        'p_inputs': {'dishes': 1},
        'p_dishes': [
          {
            'dish': 'd0',
            'title': dishes.first.title,
            'payload': <String, Object?>{},
          },
        ],
        'p_device': 'jun-phone',
      },
    );
    expect((started! as Map)['outcome'], 'started');

    await showOnWeek(tester, day, title);
    await tester.tap(find.byKey(ValueKey('feast-remove-$feastId')));
    await pumpUntilFound(
      tester,
      find.text('Your change to $_name wasn’t saved.'),
    );
    await settleBriefly(tester);
    await shoot(tester, 'online-refused-banner');
    await waitForDb(tester, () async {
      final row = await db.getOptional(
        'SELECT deleted_at FROM feast WHERE id = ?',
        [feastId],
      );
      return row != null && row['deleted_at'] == null;
    }, 'the feast back as it was');
    await showOnWeek(tester, day, title);
    expect(title, findsOneWidget);
  });
}
