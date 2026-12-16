/// What planning a feast has cost on the household's Claude key, in words.
/// Pure Dart.
///
/// The server prices every call (`feast-plan`'s `usageUsd`, at the pinned
/// model's rates) and the app only reads the sum. It is shown on *Ready* and
/// *Not quite there*, nowhere else.
library;

/// `$0.94`: dollars to the cent, a fraction of a cent as `under $0.01`.
String formatFeastSpend(double usd) {
  if (usd <= 0) return r'$0.00';
  if (usd < 0.005) return r'under $0.01';
  return '\$${usd.toStringAsFixed(2)}';
}
