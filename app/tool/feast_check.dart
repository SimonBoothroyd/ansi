// Checks a feast plan against its setup with the app's own rules, for the
// eval and for anyone reading a plan by hand. Pure Dart: the checker lives
// in a domain folder, so this runs without Flutter.
//
//   dart run tool/feast_check.dart <input.json>          # ok, or one rule per line
//   dart run tool/feast_check.dart --json <input.json>   # the same, as JSON
//   … | dart run tool/feast_check.dart -                 # read standard input
//
// The input is {"setup": …, "plan": …}. Exit 0 passes, 1 breaks a rule,
// 2 is not a setup and a plan.
import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/feast/domain/feast_check.dart';

Future<void> main(List<String> args) async {
  final asJson = args.contains('--json');
  final paths = args.where((a) => a != '--json').toList();
  if (paths.length != 1) {
    stderr.writeln(
      'usage: dart run tool/feast_check.dart [--json] <input.json | ->',
    );
    exitCode = 2;
    return;
  }
  final input = paths.single == '-'
      ? await stdin.transform(utf8.decoder).join()
      : File(paths.single).readAsStringSync();
  final report = feastCheckReport(input, asJson: asJson);
  stdout.writeln(report.output);
  exitCode = report.exitCode;
}
