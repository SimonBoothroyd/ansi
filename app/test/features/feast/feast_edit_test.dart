// Editing the plan by hand: a step dropped takes the first time that fits
// where it was put, what waits on it follows, and a clash is said about that
// move only, with the nearest time that works.
import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:ansi/features/feast/domain/feast_edit.dart';
import 'package:ansi/features/feast/domain/feast_live.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_steps.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feast_fixture.dart' as fx;

final day = DateTime(2026, 12, 25);
int at(String clock) => parseClock(clock);
DateTime on(String clock) => day.add(Duration(minutes: at(clock)));

FeastEditor editor({
  FeastLive live = FeastLive.none,
  FeastPlan? plan,
  String? now,
}) => FeastEditor(
  setup: fx.setup().servingAt(live.serveAt(at('14:00'))),
  plan: live.apply(plan ?? fx.plan(), day: day),
  live: live,
  now: now == null ? null : at(now),
);

extension on FeastEditor {
  FeastStep step(String id) => feastSteps(plan).firstWhere((s) => s.id == id);
  FeastTask task(String id) => plan.taskById(id)!;
}

Map<String, String?> starts(FeastEditDraft d) => {
  for (final e in d.changes.entries)
    e.key: e.value == null ? null : formatClock(e.value!.start),
};

void main() {
  // y1 11:45 · r1 12:00 · r2 in 12:05, out 13:05 · g1 on 13:00, off 13:40 ·
  // y2 in 13:10, out 13:30 · r3 13:30, with two cooks.

  test('dropped between two steps, it takes the first time that fits', () {
    final e = editor();
    final d = e.drop(e.task('g1'), above: e.step('r1'), below: e.step('r2'));
    expect(starts(d), {'g1': '12:00'});
    expect(d.clashes, isEmpty);
    expect(d.serveAt, at('14:00'));
    final order = [
      for (final s in feastSteps(
        FeastPlan(tasks: [for (final t in e.plan.tasks) d.changes[t.id] ?? t]),
      ))
        s.id,
    ];
    expect(order.indexOf('g1'), order.indexOf('r1') + 1);
  });

  test('it never goes into the past, nor above what it needs', () {
    final e = editor(now: '12:30');
    final up = e.drop(e.task('g1'), below: e.step('r2-out'));
    expect(up.start, at('12:30'));

    final d = e.drop(e.task('r3'), below: e.step('y1'));
    expect(d.waitsFor!.id, 'r2');
    expect(d.start, at('13:05'));
  });

  test('what waits on it follows, no further than it must', () {
    final e = editor();
    final d = e.change(e.task('r1').movedTo(at('12:20')));
    expect(starts(d), {'r1': '12:20', 'r2': '12:25'});
    // The roast is out at 13:25, so carving at 13:30 stays.
    expect(d.serveAt, at('14:00'));
    // Later, the roast is still in when the Yorkshires want its shelf and
    // more heat.
    expect(d.clashes, hasLength(2));
    expect(d.clashes, everyElement(contains('"Yorkshires bake"')));
  });

  test('a rest stays right behind what it rests, either way', () {
    final plan = fx.plan(
      (t) => t
        ..['rest'] = {
          'id': 'rest',
          'dish': 'roast',
          'label': 'Rest the roast',
          'kind': 'passive',
          'start': '13:05',
          'minutes': 15,
          'after': ['r2'],
        },
    );
    final e = editor(plan: plan);
    expect(
      starts(e.change(e.task('r2').movedTo(at('12:15')))),
      containsPair('rest', '13:15'),
    );
    expect(
      starts(e.change(e.task('r2').movedTo(at('12:06')))),
      containsPair('rest', '13:06'),
    );
  });

  test('a clash is said about the move, with the nearest time that fits', () {
    final e = editor();
    // The Yorkshires want the roast's shelf before it is out.
    final d = e.change(e.task('y2').movedTo(at('12:40')));
    expect(d.clashes, isNotEmpty);
    expect(d.clashes.join(' '), contains('‘Roast cooks’'));
    expect(d.fits, at('13:05'));
    expect(e.change(e.task('y2').movedTo(d.fits!)).clashes, isEmpty);
  });

  test('dinner moves only when something would end after it', () {
    final e = editor();
    expect(e.change(e.task('g1').movedTo(at('13:20'))).serveAt, at('14:00'));
    expect(e.change(e.task('g1').movedTo(at('13:30'))).serveAt, at('14:10'));
  });

  test('what is in, or done, is locked and never moved', () {
    final live = FeastLive(
      starts: {'r2': on('12:05')},
      ticks: {'r1': on('12:04')},
    );
    final e = editor(live: live, now: '12:10');
    expect(e.isLocked(e.task('r2')), isTrue);
    expect(e.isLocked(e.task('r1')), isTrue);
    expect(e.isLocked(e.task('g1')), isFalse);
    final d = e.change(e.task('y1').movedTo(at('12:30')));
    expect(d.changes.keys, isNot(contains('r2')));
  });

  test('an edit is kept before the nudges and extra minutes over it', () {
    final live = FeastLive(
      nudges: [
        FeastNudge(id: 'n', minutes: 6, kept: const {'y1'}, at: on('12:00')),
      ],
      extended: const {'g1': 2},
    );
    final e = editor(live: live);
    final d = e.change(e.task('g1').movedTo(at('13:30')));
    final kept = e.stored(d)['g1']!;
    expect(kept.start, at('13:24'));
    expect(kept.minutes, 40);
    final again = FeastLive(
      nudges: live.nudges,
      extended: live.extended,
      edits: [
        FeastEdit(
          id: 'e',
          at: on('12:01'),
          changes: e.stored(d),
          serveAt: e.storedServeAt(d),
        ),
      ],
    );
    expect(again.apply(fx.plan(), day: day).taskById('g1')!.start, at('13:30'));
    expect(again.serveAt(at('14:00')), d.serveAt);
  });

  test('taken out, what waited on it waits on what it waited for', () {
    final e = editor();
    final d = e.remove(e.task('r2'));
    expect(d.changes['r2'], isNull);
    expect(d.changes, contains('r2'));
    expect(d.changes['r3']!.after, ['r1']);
    expect(e.uncoveredWithout(e.task('r2')), isEmpty, reason: 'r1 cites it');
    expect(e.uncoveredWithout(e.task('g1')), {'line:g1'});
  });
}
