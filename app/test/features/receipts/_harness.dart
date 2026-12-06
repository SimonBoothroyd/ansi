/// What every receipts widget suite pumps: a vocabulary the sample payload's
/// matches resolve against, a fake ledger, and the two hosts — the scan route
/// and the ledger.
// The pumped ProviderScope IS the root scope of each test's tree.
// ignore_for_file: scoped_providers_should_specify_dependencies
library;

import 'dart:async';

import 'package:ansi/core/sync/session.dart';
import 'package:ansi/core/theme/ansi_theme.dart';
import 'package:ansi/core/units/macros.dart';
import 'package:ansi/core/units/units.dart';
import 'package:ansi/features/ingredients/data/ingredient_providers.dart';
import 'package:ansi/features/ingredients/domain/ingredient.dart';
import 'package:ansi/features/ingredients/domain/ingredient_repository.dart';
import 'package:ansi/features/ingredients/presentation/ingredient_picker.dart';
import 'package:ansi/features/planning/presentation/week_view_models.dart';
import 'package:ansi/features/receipts/data/receipt_providers.dart';
import 'package:ansi/features/receipts/data/replay_receipt_repository.dart';
import 'package:ansi/features/receipts/data/sample_receipt_payloads.dart';
import 'package:ansi/features/receipts/domain/receipt_repository.dart';
import 'package:ansi/features/receipts/domain/receipt_save.dart';
import 'package:ansi/features/receipts/presentation/receipt_date_sheet.dart';
import 'package:ansi/features/receipts/presentation/receipt_ledger_view.dart';
import 'package:ansi/features/receipts/presentation/receipt_review_body.dart';
import 'package:ansi/features/receipts/presentation/receipt_scan_view.dart';
import 'package:ansi/features/receipts/presentation/receipt_view_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import '../../helpers/fake_ingredient_repository.dart';
import '../../helpers/fake_measure_repository.dart';
import '../../helpers/fake_price_repository.dart';

const bananas = Ingredient(
  id: 'vocab-banana',
  canonicalName: 'Bananas, organic',
  defaultUnit: g,
  status: IngredientStatus.complete,
  macros: Macros(kcal: 89, protein: 1.1, carb: 23, fat: 0.3),
  source: 'seed',
);

const onion = Ingredient(
  id: 'vocab-onion',
  canonicalName: 'Yellow onion',
  defaultUnit: g,
  status: IngredientStatus.complete,
  macros: Macros(kcal: 40, protein: 1.1, carb: 9, fat: 0.1),
  source: 'seed',
);

const salmon = Ingredient(
  id: 'vocab-salmon',
  canonicalName: 'Salmon fillet',
  defaultUnit: g,
  status: IngredientStatus.complete,
  macros: Macros(kcal: 208, protein: 20, carb: 0, fat: 13),
  source: 'seed',
);

const sriracha = Ingredient(
  id: 'vocab-sriracha',
  canonicalName: 'Sriracha',
  defaultUnit: g,
  status: IngredientStatus.complete,
  macros: Macros(kcal: 93, protein: 2, carb: 19, fat: 1),
  source: 'seed',
);

const cheddar = Ingredient(
  id: 'vocab-cheddar',
  canonicalName: 'Cheddar',
  defaultUnit: g,
  status: IngredientStatus.complete,
  macros: Macros(kcal: 403, protein: 25, carb: 1.3, fat: 33),
  source: 'seed',
);

/// A row no line of the sample strip carries — what the *add a line* door
/// picks. Nothing else on screen says these words, so the picker has to find
/// it and the card that appears can only be the one just added.
const cherryTomatoes = Ingredient(
  id: 'vocab-tomato',
  canonicalName: 'Cherry tomatoes',
  defaultUnit: g,
  status: IngredientStatus.complete,
  macros: Macros(kcal: 18, protein: 0.9, carb: 3.9, fat: 0.2),
  source: 'seed',
);

const sampleVocabulary = [bananas, onion, salmon, sriracha, cheddar];

/// The sample vocabulary and the row the hand-added line is matched to.
const vocabularyWithTomatoes = [...sampleVocabulary, cherryTomatoes];

/// A vocabulary that answers the lookups the review makes, and nothing else.
class SampleVocabRepo extends ReadOnlyIngredientRepo {
  const SampleVocabRepo({this.rows = sampleVocabulary});

  final List<Ingredient> rows;

  @override
  Future<Ingredient?> byId(String id) async {
    for (final row in rows) {
      if (row.id == id) return row;
    }
    return null;
  }

  @override
  Future<Map<String, Ingredient>> byIds(Set<String> ids) async => {
    for (final row in rows)
      if (ids.contains(row.id)) row.id: row,
  };

  /// A plain contains, so the picker — the door *add a line* and *Something
  /// else* both open — finds a row a test types the name of.
  @override
  Future<IngredientMatches> search(String query, {int limit = 30}) async => (
    rows: [
      for (final row in rows)
        if (row.canonicalName.toLowerCase().contains(
          query.trim().toLowerCase(),
        ))
          row,
    ],
    guessed: false,
  );
}

/// An in-memory [ReceiptRepository] — what Save asked for, which is the
/// assertion, plus the rows the ledger reads back.
class FakeReceiptRepo implements ReceiptRepository {
  FakeReceiptRepo({List<ReceiptLedgerRow> rows = const []})
    : ledger = [...rows];

  final List<ReceiptLedgerRow> ledger;
  final saved = <ReceiptWrite>[];
  final _changes = StreamController<void>.broadcast();

  /// Makes the write fail, so a test can drive the honest-failure path.
  bool throws = false;

  @override
  Stream<List<ReceiptLedgerRow>> watchReceipts() async* {
    yield [...ledger];
    yield* _changes.stream.map((_) => [...ledger]);
  }

  @override
  Stream<StoredReceipt?> watchReceipt(String receiptId) =>
      Stream.value(stored[receiptId]);

  /// What one receipt reads back as, by id.
  final stored = <String, StoredReceipt>{};

  @override
  Future<String> saveReceipt(ReceiptWrite write) async {
    if (throws) throw StateError('no');
    saved.add(write);
    _changes.add(null);
    return 'r-${saved.length}';
  }

  /// What an edit of a saved receipt asked for, by receipt id.
  final updated = <(String, ReceiptWrite)>[];
  final deleted = <String>[];

  @override
  Future<void> updateReceipt(String receiptId, ReceiptWrite write) async {
    if (throws) throw StateError('no');
    updated.add((receiptId, write));
  }

  @override
  Future<void> deleteReceipt(String receiptId) async {
    if (throws) throw StateError('no');
    deleted.add(receiptId);
    stored.remove(receiptId);
  }
}

/// One ledger row, spelled out.
ReceiptLedgerRow ledgerRow({
  required DateTime on,
  String id = 'r1',
  String store = "TJ's",
  String source = 'photo',
  int? total = 8412,
  int lines = 24,
  int notFood = 2,
  int linesSum = 8330,
}) => (
  id: id,
  store: store,
  purchasedAt: on,
  source: source,
  subtotalCents: 8330,
  taxCents: 82,
  totalCents: total,
  lineCount: lines,
  notFoodCount: notFood,
  linesSumCents: linesSum,
  taxLinesCents: 0,
);

List<Override> receiptOverrides({
  ReceiptRepository? ledger,
  IngredientRepository? vocab,
  FakeMeasureRepo? measures,
  FakePriceRepo? prices,
  String json = sampleReceiptJson,
  Duration pace = Duration.zero,
}) => [
  // Every fixture here is from September 2026, so the ledger reads the
  // month's band as "so far" whatever the real date is.
  clockProvider.overrideWithValue(() => DateTime(2026, 9, 18, 12)),
  currentHouseholdIdProvider.overrideWithValue('h'),
  currentCookbookIdProvider.overrideWithValue('h'),
  receiptImportRepositoryProvider.overrideWithValue(
    ReplayReceiptRepository(json: json, pace: pace),
  ),
  receiptRepositoryProvider.overrideWithValue(ledger ?? FakeReceiptRepo()),
  ingredientRepositoryProvider.overrideWithValue(
    vocab ?? const SampleVocabRepo(),
  ),
  measureRepositoryProvider.overrideWithValue(measures ?? FakeMeasureRepo()),
  priceRepositoryProvider.overrideWithValue(
    prices ?? FakePriceRepo(stores: const ["TJ's", 'Whole Foods']),
  ),
];

/// The scan route under a real router, with the real ledger it comes back to
/// on Save. [at] `/receipts` starts on the ledger, as the scan is reached; the
/// default is a cold link to the scan, with nothing under it.
Widget scanHost({
  required List<Override> overrides,
  void Function(GoRouter router)? expose,
  String at = '/receipts/review',
}) {
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/receipts/review',
        builder: (_, _) => const ReceiptScanView(),
      ),
      GoRoute(path: '/receipts', builder: (_, _) => const ReceiptLedgerView()),
      GoRoute(
        path: '/receipts/:id',
        builder: (_, state) => Text('receipt ${state.pathParameters['id']}'),
      ),
    ],
  );
  expose?.call(router);
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(
      theme: ansiHostTheme(),
      routerConfig: router,
      builder: (context, child) => FTheme(
        data: ansiThemeData(),
        child: FToaster(child: child!),
      ),
    ),
  );
}

/// The ledger under a router, so a row or the scan action can be tapped.
/// [web] says which platform's words the action carries.
Widget ledgerHost({required List<Override> overrides, bool web = false}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(
        theme: ansiHostTheme(),
        routerConfig: GoRouter(
          initialLocation: '/receipts',
          routes: [
            GoRoute(
              path: '/receipts',
              builder: (_, _) => ReceiptLedgerView(web: web),
            ),
            // Declared before `:id`, as the app's router declares it.
            GoRoute(
              path: '/receipts/review',
              builder: (_, _) => const Text('the scan'),
            ),
            GoRoute(
              path: '/receipts/:id',
              builder: (_, state) =>
                  Text('receipt ${state.pathParameters['id']}'),
            ),
          ],
        ),
        builder: (context, child) => FTheme(
          data: ansiThemeData(),
          child: FToaster(child: child!),
        ),
      ),
    );

/// One saved receipt on its own page — the review, open on the rows.
Widget storedReceiptHost({
  required List<Override> overrides,
  required String receiptId,
}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp.router(
    theme: ansiHostTheme(),
    routerConfig: GoRouter(
      initialLocation: '/receipts/$receiptId',
      routes: [
        GoRoute(
          path: '/receipts/:id',
          builder: (_, state) =>
              StoredReceiptView(receiptId: state.pathParameters['id']!),
        ),
      ],
    ),
    builder: (context, child) => FTheme(
      data: ansiThemeData(),
      child: FToaster(child: child!),
    ),
  ),
);

/// A surface tall enough to hold a whole receipt at once.
///
/// The review is a long column by nature — the paper's own facts, then every
/// line — and a 600 px test window builds only the top of it, so a finder for
/// a line further down reports "not found" when the screen is perfectly
/// correct. The alternative is a scroll before every assertion, which tests
/// the scroll rather than the screen.
void tallSurface(WidgetTester tester, {double height = 3000}) {
  tester.view.physicalSize = Size(900, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Opens the *add a line* door and picks [name] in the picker, stopping on the
/// money prompt. A suite driving either of these calls
/// `filterForuiSemanticsAssertions()` first: both doors are Forui modals.
Future<void> pickALineByHand(
  WidgetTester tester, {
  String name = 'Cherry tomatoes',
}) async {
  await tester.tap(find.byKey(kReceiptAddLineKey));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, name);
  await tester.pumpAndSettle();
  // In the RESULT list: the search field carries the same words, and a finder
  // by text alone would answer with the field it was typed into.
  await tester.tap(
    find.descendant(
      of: find.byType(IngredientResultList),
      matching: find.text(name),
    ),
  );
  await tester.pumpAndSettle();
}

/// The same door, all the way through: the picker, then the money prompt.
Future<void> addALineByHand(
  WidgetTester tester, {
  String name = 'Cherry tomatoes',
  String money = '3.29',
}) async {
  await pickALineByHand(tester, name: name);
  await tester.enterText(
    find.descendant(
      of: find.byType(FDialog),
      matching: find.byType(EditableText),
    ),
    money,
  );
  await tester.pump();
  await tester.tap(find.widgetWithText(FButton, 'Use it'));
  await tester.pumpAndSettle();
}

/// Walks the scan from the intake to the review: the replay repository
/// answers instantly, so one settle is the whole read.
Future<void> runTheScan(
  WidgetTester tester,
  ProviderContainer container,
) async {
  // The photo intake is a platform door; the controller is driven directly,
  // which is what every test of this screen actually wants to exercise.
  await container
      .read(receiptScanControllerProvider.notifier)
      .scan(const ReceiptPhotos(['a.jpg']));
  await tester.pumpAndSettle();
}

/// Turns the date sheet's clock: [wheel] 0 is the hours, 1 the minutes.
Future<void> turnReceiptClock(WidgetTester tester, int wheel, int item) async {
  final wheels = find.descendant(
    of: find.byKey(kReceiptTimePickerKey),
    matching: find.byType(ListWheelScrollView),
  );
  (tester.widget<ListWheelScrollView>(wheels.at(wheel)).controller!
          as FixedExtentScrollController)
      .jumpToItem(item);
  await tester.pumpAndSettle();
}
