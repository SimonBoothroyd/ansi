/// What the `feast-plan` edge function asks of the app's own Dart, JSON in
/// and JSON out: the checker, a breakdown's checks, the breakdown's cache
/// key, the first draft, and the setup with the first turn. Pure Dart,
/// compiled to JS by `scripts/feast_bundle.sh` (`feast_server_main.dart`), so
/// the server never keeps a second copy of a rule. Each answers `{error}` for
/// input it cannot read, never a throw.
library;

import 'dart:convert';

import '../domain/feast_breakdown.dart';
import '../domain/feast_breakdown_key.dart';
import '../domain/feast_check.dart';
import '../domain/feast_inputs.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_plan_draft.dart';
import '../domain/feast_recipe_payload.dart';
import '../domain/feast_setup.dart';

/// `{setup, plan}` → `{ok, violations, clashes}`, or `{ok: false, error}`
/// naming what could not be read: what `check_plan` and `submit_plan`
/// answer. The clashes are the violations the cook decides, gathered into
/// stretches of the day ([feastClashStretches]), earliest first.
String feastServerCheck(String input) => _guard(input, (decoded) {
  final plan = decoded['plan'];
  if (plan == null) return {'ok': false, 'error': 'input.plan: required'};
  final FeastSetup setup;
  final FeastPlan parsed;
  try {
    setup = FeastSetup.fromJson(decoded['setup']);
    parsed = FeastPlan.fromJson(plan);
  } on FormatException catch (e) {
    return {'ok': false, 'error': e.message};
  }
  final violations = checkFeast(setup, parsed);
  return {
    'ok': violations.isEmpty,
    'violations': [for (final v in violations) v.toJson()],
    'clashes': [
      for (final c in feastClashStretches(setup, parsed, violations))
        c.toJson(),
    ],
  };
});

/// `{breakdown, payload}` → `{problems}`: why a breakdown of the payload's
/// recipe cannot be planned from, none when it can. An unreadable one has
/// one problem, saying what could not be read.
String feastServerBreakdownProblems(String input) => _guard(input, (decoded) {
  final payload = FeastRecipePayload.fromJson(decoded['payload']);
  final FeastBreakdown breakdown;
  try {
    breakdown = FeastBreakdown.fromJson(decoded['breakdown']);
  } on FormatException catch (e) {
    return {
      'problems': ['It could not be read: ${e.message}'],
    };
  }
  return {
    'problems': feastBreakdownProblems(
      breakdown,
      dish: payload.dish,
      requiredSources: payload.requiredSources,
    ),
  };
});

/// A dish's payload → `{key}`, the breakdown cache's key for it.
String feastServerBreakdownKey(String input) => _guard(
  input,
  (decoded) => {'key': feastBreakdownKey(FeastRecipePayload.fromJson(decoded))},
);

/// `{setup, breakdowns}` → `{check, plan, ok, violations, clashes}`: code's
/// first draft ([feastPlanDraft]), check `c1`, as the collation's first turn
/// carries it. The eval runner builds its first turn with it.
String feastServerDraft(String input) => _guard(input, (decoded) {
  final breakdowns = decoded['breakdowns'];
  if (breakdowns is! List) {
    throw const FormatException('breakdowns: a list');
  }
  return feastPlanDraftCheck(FeastSetup.fromJson(decoded['setup']), [
    for (final (i, b) in breakdowns.indexed)
      FeastBreakdown.fromJson(b, 'breakdowns[$i]'),
  ]);
});

/// `{inputs, payloads, breakdowns}` → `{setup, first_turn}`.
String feastServerBegin(String input) => _guard(input, (decoded) {
  final inputs = FeastRunInputs.fromJson(decoded['inputs']);
  final payloads = decoded['payloads'];
  final breakdowns = decoded['breakdowns'];
  if (payloads is! List || breakdowns is! List) {
    throw const FormatException('payloads and breakdowns: lists');
  }
  if (payloads.length != breakdowns.length) {
    throw const FormatException('one breakdown a payload');
  }
  final begun = feastBegin(
    inputs,
    [for (final p in payloads) FeastRecipePayload.fromJson(p)],
    [
      for (final b in breakdowns)
        if (b is Map) Map<String, Object?>.from(b) else const {},
    ],
  );
  return {'setup': begun.setup.toJson(), 'first_turn': begun.firstTurn};
});

/// [input] decoded and handed to [answer]; a body that is not a JSON object,
/// or a [FormatException] from reading it, is `{error}`.
String _guard(
  String input,
  Map<String, Object?> Function(Map<String, Object?> decoded) answer,
) {
  try {
    final decoded = jsonDecode(input);
    if (decoded is! Map) return jsonEncode({'error': 'expected an object'});
    return jsonEncode(answer(Map<String, Object?>.from(decoded)));
  } on FormatException catch (e) {
    return jsonEncode({'error': e.message});
  }
}
