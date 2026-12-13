/// Clock times in a feast. Pure Dart.
///
/// A feast is cooked on one day, so a time is a whole number of minutes
/// since that day's midnight: `13:30` is 810. The model reads and writes
/// clock text (`"13:30"`), never a count, so it copies times rather than
/// adding them up.
library;

/// Minutes in a day: the first minute that is no longer the feast's day.
const kMinutesInDay = 24 * 60;

final _clock = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$');

/// Reads `"H:MM"` or `"HH:MM"` (24-hour) as minutes since midnight.
///
/// Throws a [FormatException] for anything else, `24:00` included.
int parseClock(String text) {
  final match = _clock.firstMatch(text.trim());
  if (match == null) {
    throw FormatException('expected a 24-hour time like 13:30', text);
  }
  return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
}

/// Writes minutes since midnight as `HH:MM`.
///
/// A time before the day (a plan nudged too early) prints with a leading
/// minus, `-00:15`, so it reads as wrong instead of wrapping to the evening
/// before; a time past the day prints past `23:59`, for the same reason.
String formatClock(int minutes) {
  final sign = minutes < 0 ? '-' : '';
  final m = minutes.abs();
  final h = (m ~/ 60).toString().padLeft(2, '0');
  final mm = (m % 60).toString().padLeft(2, '0');
  return '$sign$h:$mm';
}
