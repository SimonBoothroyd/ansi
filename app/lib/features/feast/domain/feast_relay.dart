/// The `feast` edge function, as the app calls it. Pure Dart.
///
/// The function holds the household's key and the prompts; the app holds the
/// recipes, the cache and, in the collation, the conversation and every tool.
library;

/// What one breakdown call answered: the breakdown as the model wrote it, or
/// null when the model declined (`stop_reason` `refusal`).
typedef FeastBreakdownReply = ({
  Map<String, Object?>? breakdown,
  String stopReason,
});

// The interface is the seam tests fake; the collation's turn joins it.
// ignore: one_member_abstracts
abstract interface class FeastRelay {
  /// Breaks one recipe down. [recipe] is the function's `recipe` field, its
  /// `required_sources` included (`FeastRecipePayload.json`). Throws a
  /// [FeastException] when the call fails.
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe);
}

/// A feast call that failed, in words for the cook.
class FeastException implements Exception {
  const FeastException(this.message, {this.code});

  final String message;

  /// The function's `code`, when it gave one: a household-key problem
  /// (`no_key`, `key_refused`, `no_credit`, `busy`, `key_unreadable`) or
  /// `turn_cap`, which the collation answers with its best plan.
  final String? code;

  @override
  String toString() => message;
}
