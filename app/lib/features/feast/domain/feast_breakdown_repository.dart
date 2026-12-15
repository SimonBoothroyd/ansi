/// The household's cache of feast breakdowns. Pure Dart.
///
/// One row per key (`feast_breakdown_key.dart`), synced, so every phone and
/// member of the household reads what any of them paid for. A breakdown is
/// written once, after it has passed its checks, and never changed.
library;

/// One breakdown to cache: the model's answer, as it gave it, and what it was
/// read from.
typedef FeastBreakdownEntry = ({
  String key,
  String recipeId,
  double servings,
  int schemaVersion,
  String model,
  Map<String, Object?> breakdown,
});

abstract interface class FeastBreakdownRepository {
  /// The breakdown cached under [key], as stored, or null when there is none.
  Future<Map<String, Object?>?> find(String key);

  /// Caches [entry] under its key. A key already cached keeps the breakdown
  /// it has: two phones that broke one recipe down at once write one row,
  /// and the first answer stays.
  Future<void> store(FeastBreakdownEntry entry);
}
