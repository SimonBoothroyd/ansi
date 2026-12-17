/// Structural test: a feast's planning is decided by the server, never by
/// a row missing on this device.
///
/// What has synced about a run is a hint, used for two things only: the
/// Week row's badge and the edit doors. So only the files that draw those
/// read the local run (`feastRunBadgeProvider`, `feastPlanningAnywhere…`,
/// `watchBadge`, `watchAnyPlanning`); everything else that shows a run reads
/// the server through the planning controller. And a run starts only from
/// a *Plan* tap: nothing calls a run repository's `start` but the planner,
/// which only the controller's tap path calls.
///
/// **What it can be defeated by**: a provider or a method reached through
/// an alias, or a `start` called on a receiver that is not named as a
/// planner or a run repository. It stops the ordinary slip back to deciding
/// from the local copy, the one that replaced a live run once.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../helpers/source_scan.dart';

/// The local run, read.
final _localRun = RegExp(
  r'\b(feastRunBadgeProvider|feastPlanningAnywhereProvider|watchBadge|'
  r'watchAnyPlanning)\b',
);

/// The files that may read it: the badge, and the edit doors.
const _doors = {
  'feast_view_models.dart',
  'feast_week_row.dart',
  'feast_form_sheet.dart',
  'feast_kitchen_form.dart',
};

/// A run asked of the server.
final _start = RegExp(r'\b(_runs|runs|planner|_planner)\s*\.\s*start\s*\(');

void main() {
  test('only the badge and the edit doors read the local run', () {
    final offenders = <String>[];
    for (final file in dartFiles(
      Directory('lib/features/feast/presentation'),
    )) {
      final name = file.uri.pathSegments.last;
      if (_doors.contains(name)) continue;
      final source = blankNonCode(file.readAsStringSync());
      for (final m in _localRun.allMatches(source)) {
        offenders.add('${file.path}:${lineOf(source, m.start)} ${m[0]}');
      }
    }
    expect(offenders, isEmpty, reason: 'decide from the server’s read');
  });

  test('a run is started only by the planner, from the controller’s tap', () {
    final callers = <String>{};
    for (final file in dartFiles(Directory('lib'))) {
      final source = blankNonCode(file.readAsStringSync());
      if (_start.hasMatch(source)) callers.add(file.path);
    }
    expect(callers, {
      'lib/features/feast/domain/feast_planner.dart',
      'lib/features/feast/presentation/feast_planning_controller.dart',
    });
    final controller = blankNonCode(
      File(
        'lib/features/feast/presentation/feast_planning_controller.dart',
      ).readAsStringSync(),
    );
    // One call, inside the tap.
    final calls = _start.allMatches(controller).toList();
    expect(calls, hasLength(1));
    final tap = controller.indexOf('Future<void> _tap(');
    expect(tap, greaterThan(-1));
    final after = controller.indexOf('\n  }\n', tap);
    expect(calls.single.start, inInclusiveRange(tap, after));
  });
}
