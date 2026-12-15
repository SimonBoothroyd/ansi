/// What a cached feast breakdown is filed under. Pure Dart.
///
/// A breakdown is the model's reading of one recipe at one servings, under
/// one prompt and schema, by one model. The key is a sha-256 over all four,
/// so an edited recipe, other servings, a new schema version or a new model
/// pin is a different key, and the cache simply misses. Nothing else is in
/// it: a recipe untouched since its breakdown makes no model call.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'feast_recipe_payload.dart';

/// The model the `feast` function breaks a recipe down with:
/// `CLAUDE_FEAST_MODEL` in `supabase/functions/_shared/adapters/claude_feast.ts`,
/// mirrored here because the key is computed before any call is made. A test
/// reads the TypeScript and fails when the two disagree.
const feastModelPin = 'claude-opus-5-5';

/// The breakdown prompt and schema's version:
/// `FEAST_BREAKDOWN_SCHEMA_VERSION` in
/// `supabase/functions/_shared/prompts/feast.ts`, held to this number by the
/// same test. The function's own test moves it whenever the prompt or the
/// schema changes.
const feastBreakdownSchemaVersion = 1;

/// The cache key for [recipe]: lower-case hex sha-256 of the canonical JSON
/// of the recipe as it is sent, the schema version and the model.
String feastBreakdownKey(
  FeastRecipePayload recipe, {
  int schemaVersion = feastBreakdownSchemaVersion,
  String model = feastModelPin,
}) {
  final canonical = feastCanonicalJson({
    'model': model,
    'recipe': recipe.json,
    'schema_version': schemaVersion,
  });
  return sha256.convert(utf8.encode(canonical)).toString();
}

/// [value] as JSON with every object's keys sorted and every whole number
/// written as an int, so two encodings of one value are one string whatever
/// order its maps were built in.
String feastCanonicalJson(Object? value) => jsonEncode(_canonical(value));

Object? _canonical(Object? value) => switch (value) {
  final Map<Object?, Object?> map => {
    for (final key in map.keys.map((k) => k! as String).toList()..sort())
      key: _canonical(map[key]),
  },
  final List<Object?> list => [for (final e in list) _canonical(e)],
  final double n when n.isFinite && n == n.truncateToDouble() => n.toInt(),
  _ => value,
};
