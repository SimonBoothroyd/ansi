/// What planning a feast has cost on the household's Claude key. Pure Dart.
///
/// Every `result` the `feast` function sends carries the call's `usage`
/// (`input_tokens`, `output_tokens`, `cache_read_tokens`,
/// `cache_write_tokens`); the spend is their sum, priced at the pinned
/// model's rates. It is shown on *Ready* and *Not quite there*, nowhere else.
library;

/// The feast model's rates in US dollars per million tokens. The source is
/// the eval's price list, `evals/runner/pricing.ts`, row `claude-opus-5-5`:
/// the model `feastModelPin` names.
const feastRatesUsdPerMillion = (
  input: 4.0,
  output: 20.0,
  cacheRead: 0.20,
  cacheWrite: 5.0,
);

/// One call's usage in dollars. A count the function could not give is zero:
/// the figure is what is known to have been spent, never a guess.
double feastUsageUsd(Map<String, Object?> usage) {
  double count(String key) {
    final value = usage[key];
    return value is num && value > 0 ? value.toDouble() : 0;
  }

  const r = feastRatesUsdPerMillion;
  return (count('input_tokens') * r.input +
          count('output_tokens') * r.output +
          count('cache_read_tokens') * r.cacheRead +
          count('cache_write_tokens') * r.cacheWrite) /
      1e6;
}

/// `$0.94`: dollars to the cent, a fraction of a cent as `under $0.01`.
String formatFeastSpend(double usd) {
  if (usd <= 0) return r'$0.00';
  if (usd < 0.005) return r'under $0.01';
  return '\$${usd.toStringAsFixed(2)}';
}
