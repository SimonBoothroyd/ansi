/// The collation's first user turn, held to the shape the function reads.
///
/// The fixture's `collate_turn` is the turn `feast.test.ts` sends; the turn
/// this phone writes from the same setup must carry the same keys, in the
/// same order, all the way down.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_inputs.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:flutter_test/flutter_test.dart';

const _examplePath =
    '../supabase/functions/_shared/prompts/__fixtures__/feast_example.json';

Map<String, Object?> _fixture() =>
    jsonDecode(File(_examplePath).readAsStringSync()) as Map<String, Object?>;

/// Every key path in [json], in order, lists read through their first item.
List<String> _keys(Object? json, [String at = '']) => switch (json) {
  final Map<String, Object?> map => [
    for (final e in map.entries) ...[
      '$at.${e.key}',
      ..._keys(e.value, '$at.${e.key}'),
    ],
  ],
  final List<Object?> list when list.isNotEmpty => _keys(list.first, '$at[]'),
  _ => const [],
};

Object? _nulls(Object? json) => switch (json) {
  null => true,
  final Map<String, Object?> map => map.values.any((v) => _nulls(v) == true),
  final List<Object?> list => list.any((v) => _nulls(v) == true),
  _ => false,
};

void main() {
  final fixture = _fixture();
  final setup = FeastSetup.fromJson(fixture['setup']);
  final breakdown = fixture['breakdown']! as Map<String, Object?>;

  Map<String, Object?> turn() =>
      jsonDecode(
            feastCollateTurn(
              title: 'Sunday lunch',
              day: DateTime(2026, 12, 20),
              servings: 4,
              setup: setup,
              breakdowns: [breakdown],
            ),
          )
          as Map<String, Object?>;

  test('the turn is title, day, servings, setup, breakdowns, draft', () {
    final t = turn();
    expect(t.keys, [
      'title',
      'day',
      'servings',
      'setup',
      'breakdowns',
      'draft',
    ]);
    expect(t['day'], '2026-12-20');
    expect((t['setup']! as Map).keys, [
      'serve_at',
      'kitchen',
      'cooks',
      'dishes',
      'required_sources',
    ]);
    expect(((t['setup']! as Map)['kitchen']! as Map).keys, [
      'ovens',
      'hob_rings',
    ]);
  });

  test('the timers and holds stay with the checker', () {
    expect(setup.timers, isNotEmpty);
    final s = turn()['setup']! as Map<String, Object?>;
    expect(s.containsKey('timers'), isFalse);
    expect(s.containsKey('holds'), isFalse);
  });

  test("the draft is code's, check c1, with what the checker says", () {
    final draft = turn()['draft']! as Map<String, Object?>;
    expect(draft.keys, ['check', 'plan', 'ok', 'violations', 'clashes']);
    expect(draft['check'], 'c1');
    final tasks = (draft['plan']! as Map)['tasks']! as List;
    expect([for (final t in tasks) (t as Map)['id']], ['gravy-1', 'gravy-2']);
    // The same draft as the fixture's, to the letter: the function and the
    // eval runner read it the way this phone's Dart writes it.
    final want = fixture['collate_turn']! as Map<String, Object?>;
    expect(jsonEncode(draft), jsonEncode(want['draft']));
  });

  test('nothing in the setup is null', () {
    expect(_nulls(turn()['setup']), isFalse);
  });

  test(
    'key for key the fixture collate_turn',
    () {
      final want = fixture['collate_turn']! as Map<String, Object?>;
      final got = turn();
      expect(_keys(got['setup']), _keys(want['setup']));
      expect(got.keys, want.keys);
      expect(got['setup'], want['setup']);
    },
    skip: fixture.containsKey('collate_turn')
        ? false
        : 'the function side of this contract lands with its merge',
  );
}
