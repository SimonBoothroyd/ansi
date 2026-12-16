/// The invariant behind `jsonbColumnsByTable` in `core/sync/connector.dart`:
/// **every `jsonb` column on a synced table is decoded before upload.**
///
/// PowerSync's local SQLite holds JSON as TEXT; a column the connector does
/// not decode reaches Postgres as a jsonb *string* and every server-side
/// `?`, `||` and `jsonb_array_elements` over it is silently wrong.
/// `ingredient.allowed_units` (0012) lived outside the map from the day it
/// was declared until 2026-09-03, when pgTAP over smoke-created rows caught
/// it (0028 repairs the stored rows). A column is declared once, in a
/// migration; this test reads the declarations so the map cannot fall behind
/// a second time.
///
/// **What it reads:** every `supabase/migrations/*.sql`, for a column
/// declared `jsonb` inside a `create table` block and for an `alter table …
/// add column … jsonb` — including the multi-clause form, where one `alter
/// table` adds several columns separated by commas, because that is how a
/// migration that adds a pair of columns is naturally written — and for an
/// `alter column … type`, which makes a column jsonb or takes it out of
/// jsonb, read in migration order so the last word stands. Tables that
/// never sync to a device (`usda_food`, ADR-0005) are excluded by name — the
/// exclusion list is the only thing here that is not derived, and it must stay
/// short.
library;

import 'dart:io';

import 'package:ansi/core/sync/connector.dart';
import 'package:flutter_test/flutter_test.dart';

/// Server-only tables: never in `schema.dart`, never through the connector
/// (a feast run's conversation, 0069, is the server's alone).
const _serverOnly = {'usda_food', 'feast_run_message'};

Map<String, Set<String>> jsonbColumnsInMigrations(Iterable<File> files) {
  final found = <String, Set<String>>{};
  final createTable = RegExp(
    r'create\s+table\s+(?:if\s+not\s+exists\s+)?(\w+)\s*\((.*?)\n\);',
    caseSensitive: false,
    dotAll: true,
  );
  final column = RegExp(r'^\s*(\w+)\s+jsonb\b', multiLine: true);
  // The whole statement, then every `add column` clause inside it: an alter
  // adding two columns at once puts the second one several commas away from
  // the table's name, and a pattern that insisted on adjacency would read
  // such a migration as adding nothing.
  final alter = RegExp(
    r'alter\s+table\s+(?:if\s+exists\s+)?(\w+)\b([^;]*);',
    caseSensitive: false,
  );
  final addColumn = RegExp(
    r'add\s+column\s+(?:if\s+not\s+exists\s+)?(\w+)\s+jsonb\b',
    caseSensitive: false,
  );
  final retype = RegExp(
    r'alter\s+column\s+(\w+)\s+(?:set\s+data\s+)?type\s+(\w+)',
    caseSensitive: false,
  );
  final inOrder = files.toList()
    ..sort(
      (a, b) => a.uri.pathSegments.last.compareTo(b.uri.pathSegments.last),
    );
  for (final file in inOrder) {
    final source = file.readAsStringSync();
    for (final t in createTable.allMatches(source)) {
      for (final c in column.allMatches(t.group(2)!)) {
        found.putIfAbsent(t.group(1)!, () => {}).add(c.group(1)!);
      }
    }
    for (final a in alter.allMatches(source)) {
      for (final c in addColumn.allMatches(a.group(2)!)) {
        found.putIfAbsent(a.group(1)!, () => {}).add(c.group(1)!);
      }
      for (final c in retype.allMatches(a.group(2)!)) {
        final columns = found.putIfAbsent(a.group(1)!, () => {});
        final column = c.group(1)!;
        if (c.group(2)!.toLowerCase() == 'jsonb') {
          columns.add(column);
        } else {
          columns.remove(column);
        }
      }
    }
  }
  return found
    ..removeWhere((_, columns) => columns.isEmpty)
    ..removeWhere((table, _) => _serverOnly.contains(table));
}

void main() {
  test('the connector decodes every jsonb column the migrations declare', () {
    final files = Directory('../supabase/migrations')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .toList();
    expect(files, isNotEmpty);

    final declared = jsonbColumnsInMigrations(files);
    // The derivation still sees the columns it was written for.
    expect(
      declared['ingredient'],
      containsAll(<String>['macros', 'allowed_units']),
    );
    expect(declared['recipe'], contains('steps'));
    expect(declared['plan_entry'], contains('eaters'));
    // And a column taken out of jsonb leaves it.
    expect(declared['feast'], isNot(contains('cooks')));

    expect(
      jsonbColumnsByTable,
      equals(declared),
      reason:
          'a jsonb column declared in supabase/migrations is not decoded by '
          'the connector (or the map names one the migrations do not) — '
          'add it to jsonbColumnsByTable in core/sync/connector.dart',
    );
  });
}
