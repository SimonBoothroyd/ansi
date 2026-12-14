/// Strict readers for a feast's JSON. Pure Dart.
///
/// A plan arrives from a model and a setup from a case file, so both are
/// parsed at the boundary: a missing or mistyped field throws a
/// [FormatException] that names its path (`plan.tasks[3].start`), which is
/// the sentence the model reads back to fix it. Keys a reader does not know
/// are ignored, so a plan a newer build saved still opens.
library;

import 'feast_clock.dart';

Map<String, Object?> readMap(Object? json, String path) {
  if (json is Map<String, Object?>) return json;
  if (json is Map) return json.cast<String, Object?>();
  throw FormatException('$path: expected an object');
}

List<Object?> readList(Map<String, Object?> map, String key, String path) {
  final value = map[key];
  if (value is List) return value.cast<Object?>();
  throw FormatException('$path.$key: expected a list');
}

String readString(Map<String, Object?> map, String key, String path) {
  final value = map[key];
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('$path.$key: expected a non-empty string');
}

String? readOptionalString(Map<String, Object?> map, String key, String path) {
  if (map[key] == null) return null;
  return readString(map, key, path);
}

int readInt(Map<String, Object?> map, String key, String path) {
  final value = map[key];
  if (value is int) return value;
  if (value is double && value == value.roundToDouble()) return value.toInt();
  throw FormatException('$path.$key: expected a whole number');
}

int? readOptionalInt(Map<String, Object?> map, String key, String path) {
  if (map[key] == null) return null;
  return readInt(map, key, path);
}

int readNonNegativeInt(Map<String, Object?> map, String key, String path) {
  final value = readInt(map, key, path);
  if (value >= 0) return value;
  throw FormatException('$path.$key: expected zero or more, got $value');
}

int readPositiveInt(Map<String, Object?> map, String key, String path) {
  final value = readInt(map, key, path);
  if (value > 0) return value;
  throw FormatException('$path.$key: expected more than zero, got $value');
}

int readClock(Map<String, Object?> map, String key, String path) {
  final text = readString(map, key, path);
  try {
    return parseClock(text);
  } on FormatException {
    throw FormatException(
      '$path.$key: expected a 24-hour time like 13:30, got "$text"',
    );
  }
}

List<String> readStringList(Map<String, Object?> map, String key, String path) {
  final list = readList(map, key, path);
  return [
    for (final (i, v) in list.indexed)
      if (v is String && v.trim().isNotEmpty)
        v
      else
        throw FormatException('$path.$key[$i]: expected a non-empty string'),
  ];
}

/// `false` when the key is missing or null: a field added after some JSON
/// was saved reads as its default there.
bool readOptionalBool(Map<String, Object?> map, String key, String path) {
  final value = map[key];
  if (value == null) return false;
  if (value is bool) return value;
  throw FormatException('$path.$key: expected true or false');
}
