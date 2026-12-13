/// The tour as a launch meets it: the welcome on a fresh phone, the
/// what's-new sheet and its release tour after an update, nothing over a
/// deep-linked page, and Account's replay row.
///
/// The shell is a stand-in router whose pages carry the anchors the tours
/// name, under the real overlay and launcher; the server is a fake
/// households repository.
library;

import 'package:ansi/core/router/app_router.dart';
import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/features/account/data/household_providers.dart';
import 'package:ansi/features/account/domain/households_repository.dart';
import 'package:ansi/features/tour/data/tour_seen_store.dart';
import 'package:ansi/features/tour/domain/release_notes.dart';
import 'package:ansi/features/tour/presentation/replay_tour_row.dart';
import 'package:ansi/features/tour/presentation/tour_launcher.dart';
import 'package:ansi/shared/ansi_tour.dart';
import 'package:ansi/shared/tour_anchor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fonts.dart';
import '../../helpers/forui_semantics.dart';

Home _home(String id, String name) => Home(
  id: id,
  name: name,
  currency: 'USD',
  weekStartsOn: 1,
  members: const [HomeMember(id: 'm1', name: 'Ada', here: true, me: true)],
);

class _Households implements HouseholdsRepository {
  _Households(this.homes);

  final List<Home> homes;

  @override
  Future<Household> household() async => Household(homes: homes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Ready extends SessionController {
  @override
  SessionState build() =>
      const SessionReady((userId: 'u1', householdId: 'oak'));
}

Widget _tab(String name, {String? anchor}) => Center(
  child: anchor == null
      ? Text(name)
      : TourAnchor(id: anchor, child: Text(name)),
);

late GoRouter _router;

Future<void> _pump(
  WidgetTester tester, {
  String initial = '/',
  List<Home>? homes,
}) async {
  filterForuiSemanticsAssertions();
  tester.view
    ..physicalSize = const Size(402 * 3, 874 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  _router = GoRouter(
    initialLocation: initial,
    routes: [
      ShellRoute(
        navigatorKey: ansiShellNavigatorKey,
        builder: (context, state, child) => AnsiTourOverlay(
          child: TourLauncher(
            child: Column(
              children: [
                Expanded(child: child),
                // The bar's four destinations.
                Row(
                  children: [
                    for (final id in kNavAnchorIds)
                      Expanded(
                        child: TourAnchor(
                          id: id,
                          child: const SizedBox(height: 56),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => _tab('Library', anchor: 'library.account'),
          ),
          GoRoute(
            path: '/week',
            builder: (_, _) => _tab('Week', anchor: 'week.add'),
          ),
          GoRoute(path: '/cook', builder: (_, _) => _tab('Cook')),
          GoRoute(path: '/shop', builder: (_, _) => _tab('Shop')),
          GoRoute(
            path: '/account',
            builder: (_, _) => Column(
              children: [
                const TourAnchor(id: 'account.homes', child: Text('Homes')),
                FItemGroup(children: const [ReplayTourRow()]),
              ],
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(_router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(_Ready.new),
        householdsRepositoryProvider.overrideWithValue(
          _Households(homes ?? [_home('oak', 'Oak Road')]),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: _router,
        builder: (context, child) => FTheme(
          data: ansiThemeData(),
          child: FToaster(child: child!),
        ),
      ),
    ),
  );
}

/// Past the launcher's first look for an idle shell, and settled.
Future<void> _launch(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(kTourIdlePoll);
  await tester.pumpAndSettle();
}

/// A tour step's arrival: its anchor's first look, then the glide.
Future<void> _arrive(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 60));
  await tester.pumpAndSettle();
}

/// What this phone has seen before the launch.
void _seen({bool welcome = false, List<String> notes = const []}) =>
    SharedPreferences.setMockInitialValues({
      if (welcome) TourSeenStore.welcomeKey: true,
      if (notes.isNotEmpty) TourSeenStore.notesKey: notes,
    });

/// The sheet's tag, its words held together by no-break spaces.
const _tag = 'ON\u00A0THE\u00A0TOUR';

void main() {
  // The sheet's buttons are measured: the test font's square glyphs would
  // overflow a label that fits a phone.
  setUpAll(loadAnsiFonts);

  final allNotes = [for (final n in releaseNotes) n.id];

  testWidgets('a fresh phone is asked, and the tour walks from Library', (
    tester,
  ) async {
    _seen();
    await _pump(tester);
    await _launch(tester);

    expect(find.text('A quick look round?'), findsOneWidget);
    expect(find.text('4 stops. Replay any time from Account.'), findsOneWidget);

    await tester.tap(find.text('Show me'));
    await _arrive(tester);
    expect(find.text('1 OF 4 · LIBRARY'), findsOneWidget);
    expect(find.text('Your recipes'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await _arrive(tester);
    expect(_router.state.uri.path, '/week');
    expect(find.text('Put a meal on a day'), findsOneWidget);
  });

  testWidgets('Not now counts as had: no notes follow it', (tester) async {
    _seen();
    await _pump(tester);
    await _launch(tester);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(find.byType(TourCardView), findsNothing);
    final seen = await TourSeenStore().read();
    expect(seen.welcome, isTrue);
    expect(seen.notes, allNotes.toSet());
  });

  testWidgets('two homes make it five stops', (tester) async {
    _seen();
    await _pump(
      tester,
      homes: [_home('oak', 'Oak Road'), _home('lis', 'Lisbon')],
    );
    await _launch(tester);

    expect(find.text('5 stops. Replay any time from Account.'), findsOneWidget);
  });

  testWidgets('nothing opens over a deep-linked page until a tab is back', (
    tester,
  ) async {
    _seen();
    await _pump(tester, initial: '/account');
    await _launch(tester);
    await tester.pump(kTourIdlePoll * 3);
    expect(find.text('A quick look round?'), findsNothing);

    _router.go('/');
    await tester.pumpAndSettle();
    await _launch(tester);
    expect(find.text('A quick look round?'), findsOneWidget);
  });

  testWidgets('a phone that has seen everything gets nothing', (tester) async {
    _seen(welcome: true, notes: allNotes);
    await _pump(tester);
    await _launch(tester);
    await tester.pump(kTourIdlePoll * 3);

    expect(find.byType(TourCardView), findsNothing);
    expect(find.byType(AnsiTourOverlay), findsOneWidget);
    expect(find.text('Homes'), findsNothing);
  });

  group("what's new", () {
    testWidgets('the sheet lists every bullet, marks the stops, and counts '
        'them', (tester) async {
      _seen(welcome: true);
      await _pump(tester);
      await _launch(tester);

      expect(find.text('NEW IN 0.44'), findsOneWidget);
      expect(find.text('Homes'), findsOneWidget);
      expect(find.textContaining(_tag, findRichText: true), findsNWidgets(3));
      expect(
        find.textContaining('One Claude key per household', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Take the tour · 3 stops'), findsOneWidget);
      expect(find.text('Got it'), findsOneWidget);
      // Seen as it opens, so a second launch never shows it again.
      expect((await TourSeenStore().read()).notes, contains('v0.44.0'));
    });

    testWidgets('the tag never breaks inside itself, on the longest title', (
      tester,
    ) async {
      _seen(welcome: true);
      await _pump(tester);
      await _launch(tester);

      const title = 'One household, more than one home';
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().startsWith(title),
        ),
      );
      final text = paragraph.text.toPlainText();
      final at = text.indexOf(_tag);
      expect(at, greaterThan(0));
      final lines = {
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + _tag.length),
        ))
          box.top,
      };
      expect(lines, hasLength(1), reason: 'the tag is one unbroken run');
      // At 402 points the title fills its line, so the tag is the run that
      // moved: this is the layout the tag used to break in.
      final titleTop = paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 1),
          )
          .first
          .top;
      expect(lines.single, greaterThan(titleTop));
    });

    testWidgets('Take the tour walks only the new things', (tester) async {
      _seen(welcome: true);
      await _pump(tester);
      await _launch(tester);
      await tester.tap(find.text('Take the tour · 3 stops'));
      await _arrive(tester);

      expect(find.text('NEW IN 0.44 · 1 OF 3'), findsOneWidget);
      expect(find.text('Homes are on Account'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await _arrive(tester);
      expect(_router.state.uri.path, '/account');
      expect(find.text('One household, more than one home'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await _arrive(tester);
      expect(find.text('Say which home you’re in'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(TourCardView), findsNothing);
    });

    testWidgets('Got it closes the sheet and starts nothing', (tester) async {
      _seen(welcome: true);
      await _pump(tester);
      await _launch(tester);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      expect(find.text('Take the tour · 3 stops'), findsNothing);
      expect(find.byType(TourCardView), findsNothing);
    });
  });

  testWidgets('Replay on Account runs the welcome from its first stop', (
    tester,
  ) async {
    _seen(welcome: true, notes: allNotes);
    await _pump(tester, initial: '/account');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Replay the welcome tour'));
    await _arrive(tester);

    expect(find.text('A quick look round?'), findsNothing);
    expect(find.text('Your recipes'), findsOneWidget);
    expect(_router.state.uri.path, '/');
  });
}
