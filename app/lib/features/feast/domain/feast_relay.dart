/// The `feast` edge function, as the app calls it. Pure Dart.
///
/// The function holds the household's key and the prompts; the app holds the
/// recipes, the cache and, in the collation, the conversation and every tool.
library;

/// What one breakdown call answered: the breakdown as the model wrote it, or
/// null when the model declined (`stop_reason` `refusal`), and what it cost.
typedef FeastBreakdownReply = ({
  Map<String, Object?>? breakdown,
  String stopReason,
  Map<String, Object?> usage,
});

/// One agent turn of the collation: its blocks exactly as the model wrote
/// them (thinking with its signature, text, tool calls), to go back
/// verbatim, and what it cost.
typedef FeastCollateReply = ({
  List<Map<String, Object?>> content,
  String stopReason,
  Map<String, Object?> usage,
});

/// The seam tests fake.
abstract interface class FeastRelay {
  /// Breaks one recipe down. [recipe] is the function's `recipe` field, its
  /// `required_sources` included (`FeastRecipePayload.json`). Throws a
  /// [FeastException] when the call fails.
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe);

  /// One turn of the plan's conversation. [messages] is the whole
  /// conversation so far, ending on the app's turn; [round] counts from 1
  /// and goes up by one each time the cook says *Keep planning*, which gives
  /// the agent as many turns again. Throws a [FeastException] with code
  /// `turn_cap` once the round's turns are used up.
  Future<FeastCollateReply> collate(
    List<Map<String, Object?>> messages, {
    required int round,
  });
}

/// A feast call that failed, in words for the cook.
/// [FeastException.code] when the app gave up waiting: nothing for too long,
/// or too long in all. The function never sends it.
const feastTooLong = 'too_long';

class FeastException implements Exception {
  const FeastException(this.message, {this.code});

  final String message;

  /// The function's `code`, when it gave one: a household-key problem
  /// (`no_key`, `key_refused`, `no_credit`, `busy`, `key_unreadable`) or
  /// `turn_cap`, which the collation answers with its best plan; or
  /// [feastTooLong], the app's own wait running out.
  final String? code;

  @override
  String toString() => message;
}
