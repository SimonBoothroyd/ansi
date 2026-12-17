/// The feast form's save through [RemoteFeastSaver]: the wait for this
/// device's own writes to go up first, what it sends `feast_save`, each
/// refusal read as its kind, no answer as *unreachable*, and the wait for
/// the saved feast to come down, on the real PowerSync schema.
library;

import 'dart:async';
import 'dart:io';

import 'package:ansi/features/feast/data/feast_providers.dart'
    show feastUploadsOf;
import 'package:ansi/features/feast/data/feast_saver_impl.dart';
import 'package:ansi/features/feast/domain/feast.dart';
import 'package:ansi/features/feast/domain/feast_run.dart'
    show FeastUnreachable;
import 'package:ansi/features/feast/domain/feast_saver.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/test_db.dart';

const _feast = 'aa000000-0000-0000-0000-0000000000f1';

const _draft = FeastDraft(
  name: ' Christmas dinner ',
  mealSlot: 'Dinner',
  eatAt: 14 * 60,
  eaterIds: ['m-ada'],
  guests: 2,
  cooks: 9,
  dishes: [
    FeastDishPick(recipeId: 'r-roast', title: 'Nut Roast', servingsBase: 6),
    FeastDishPick(recipeId: 'r-gravy', title: 'Gravy', servingsBase: 4),
  ],
  scaleToRecipeId: 'r-roast',
);

void main() {
  late PowerSyncDatabase db;
  late Directory dir;
  late List<(String, Map<String, Object?>)> calls;
  late Future<Object?> Function() answer;
  late Future<FeastUploads> Function() uploads;
  late List<Duration> waited;
  late RemoteFeastSaver saver;

  setUp(() async {
    (db, dir) = await openTestDb();
    calls = [];
    answer = () async => null;
    uploads = () async => FeastUploads.done;
    waited = [];
    saver = RemoteFeastSaver(
      rpc: (fn, params) {
        calls.add((fn, params));
        return answer();
      },
      db: db,
      householdId: 'home-1',
      uploads: (within) {
        waited.add(within);
        return uploads();
      },
      lands: const Duration(milliseconds: 300),
    );
  });

  tearDown(() => closeTestDb(db, dir));

  Future<void> save() => saver.save(
    feastId: _feast,
    weekStart: DateTime(2026, 12, 21),
    dayOfWeek: 4,
    draft: _draft,
  );

  test('it sends the form as feast_save reads it', () async {
    await save();
    final (fn, params) = calls.single;
    expect(fn, 'feast_save');
    expect(params['p_feast'], _feast);
    expect(params['p_household'], 'home-1');
    expect(params['p_week_start'], '2026-12-21');
    expect(params['p_day'], 4);
    expect(params['p_draft'], {
      'name': 'Christmas dinner',
      'meal_slot': 'Dinner',
      'eat_at': '14:00',
      'eaters': ['m-ada'],
      'guests': 2,
      'cooks': 4,
      'servings': 6,
      'scale_to_recipe_id': 'r-roast',
      'dishes': ['r-roast', 'r-gravy'],
    });
  });

  test(
    'it sends nothing until this device’s own writes have gone up',
    () async {
      final drained = Completer<FeastUploads>();
      uploads = () => drained.future;
      final saving = save();
      await pumpEventQueue();
      expect(calls, isEmpty, reason: 'a recipe it names may not be up yet');
      expect(waited, [feastSaveUploads]);
      drained.complete(FeastUploads.done);
      await saving;
      expect(calls.single.$1, 'feast_save');
    },
  );

  test('writes still waiting past the deadline: it saves anyway', () async {
    uploads = () async => FeastUploads.pending;
    await save();
    expect(calls, hasLength(1));
  });

  test('offline, it says so at once and sends nothing', () async {
    uploads = () async => FeastUploads.offline;
    await expectLater(save(), throwsA(isA<FeastUnreachable>()));
    expect(calls, isEmpty);
  });

  test('the wait: done with nothing queued, offline at once with writes '
      'queued and no connection', () async {
    expect(
      await feastUploadsOf(db, const Duration(seconds: 10)),
      FeastUploads.done,
    );
    await db.execute(
      'INSERT INTO feast (id, household_id, name, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [_feast, 'home-1', 'Christmas dinner', 'x', 'x'],
    );
    final started = DateTime.now();
    expect(
      await feastUploadsOf(db, const Duration(seconds: 10)),
      FeastUploads.offline,
    );
    expect(
      DateTime.now().difference(started),
      lessThan(const Duration(seconds: 1)),
    );
  });

  test('each refusal reads as its kind', () async {
    for (final (code, why) in [
      ('23514', FeastSaveRefusal.planning),
      ('P0002', FeastSaveRefusal.gone),
      ('42501', FeastSaveRefusal.other),
      ('22023', FeastSaveRefusal.other),
    ]) {
      answer = () async => throw PostgrestException(message: 'no', code: code);
      await expectLater(
        save(),
        throwsA(isA<FeastSaveRefused>().having((e) => e.why, 'why', why)),
      );
    }
  });

  test('no answer is unreachable', () async {
    answer = () async => throw const SocketException('offline');
    await expectLater(save(), throwsA(isA<FeastUnreachable>()));
  });

  test('a yes waits for the saved feast to come down', () async {
    answer = () async => {
      'feast_id': _feast,
      'updated_at': '2026-12-20T10:00:05.000+00:00',
    };
    var done = false;
    final saving = save().then((_) => done = true);
    await pumpEventQueue();
    expect(done, isFalse, reason: 'not here yet');
    await db.execute(
      'INSERT INTO feast (id, household_id, name, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [_feast, 'home-1', 'Christmas dinner', 'x', '2026-12-20T10:00:05Z'],
    );
    await saving;
    expect(done, isTrue);
  });

  test('and closes anyway when sync is slow', () async {
    answer = () async => {
      'feast_id': _feast,
      'updated_at': '2026-12-20T10:00:05.000+00:00',
    };
    await save();
  });
}
