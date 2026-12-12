/// Riverpod wiring for the home's row ([weekShape], [householdCurrency]),
/// for the household and its homes ([myHousehold]), and for the household's
/// Claude key ([claudeKey]).
///
/// [weekShape] and [householdCurrency] are synchronous because their readers
/// have no loading state; each holds its default until the row arrives, then
/// re-draws.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/money.dart';
import '../../../core/sync/database.dart';
import '../../../core/sync/session.dart';
import '../../../core/week_shape.dart';
import '../domain/claude_key_repository.dart';
import '../domain/household_repository.dart';
import '../domain/households_repository.dart';
import 'claude_key_repository_impl.dart';
import 'household_repository_impl.dart';
import 'households_repository_impl.dart';

part 'household_providers.g.dart';

@Riverpod(keepAlive: true)
HouseholdRepository householdRepository(Ref ref) => SqliteHouseholdRepository(
  ref.watch(databaseProvider),
  householdId: ref.watch(currentHouseholdIdProvider),
  flipWeekStart: ref.watch(flipWeekStartProvider),
);

/// The `set_household_week_start` RPC as a function, so the widget that
/// offers the flip can be tested without a Supabase client.
@Riverpod(keepAlive: true)
FlipWeekStart flipWeekStart(Ref ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return (householdId, startsOn) async => supabase.rpc<dynamic>(
    'set_household_week_start',
    params: {'p_household_id': householdId, 'p_starts_on': startsOn},
  );
}

@Riverpod(keepAlive: true)
Stream<WeekShape> weekShapeStream(Ref ref) =>
    ref.watch(householdRepositoryProvider).watchWeekShape();

/// The household's week shape, as a plain value. Monday until the row
/// arrives, or while the database cannot be reached.
@Riverpod(keepAlive: true)
WeekShape weekShape(Ref ref) =>
    ref.watch(weekShapeStreamProvider).value ?? WeekShape.monday;

@Riverpod(keepAlive: true)
Stream<Currency> householdCurrencyStream(Ref ref) {
  // Read at the app root, so before a session it answers rather than throws.
  if (ref.watch(sessionControllerProvider) is! SessionReady) {
    return Stream.value(Currency.usd);
  }
  return ref.watch(householdRepositoryProvider).watchCurrency();
}

/// The household's currency, as a plain value. USD until the row arrives.
/// The app root copies it into [moneyCurrency].
@Riverpod(keepAlive: true)
Currency householdCurrency(Ref ref) =>
    ref.watch(householdCurrencyStreamProvider).value ?? Currency.usd;

/// The household functions as one call, so a test can fake them.
@Riverpod(keepAlive: true)
HouseholdRpc householdRpc(Ref ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return (fn, params) => supabase.rpc<dynamic>(fn, params: params);
}

@Riverpod(keepAlive: true)
HouseholdsRepository householdsRepository(Ref ref) =>
    RpcHouseholdsRepository(ref.watch(householdRpcProvider));

/// The person's household and its homes, from the server. Fetched when
/// Account opens; an error is "offline" to its reader.
@riverpod
Future<Household> myHousehold(Ref ref) =>
    ref.watch(householdsRepositoryProvider).household();

/// `set-claude-key` as one call, so a test can fake it.
@Riverpod(keepAlive: true)
SetClaudeKeyCall setClaudeKeyCall(Ref ref) {
  final functions = ref.watch(supabaseClientProvider).functions;
  return (body) => functions.invoke('set-claude-key', body: body);
}

/// The household's key, on the household's own id (its homes'
/// `cookbook_id`).
@Riverpod(keepAlive: true)
ClaudeKeyRepository claudeKeyRepository(Ref ref) => SqliteClaudeKeyRepository(
  ref.watch(databaseProvider),
  householdId: ref.watch(currentCookbookIdProvider),
  call: ref.watch(setClaudeKeyCallProvider),
);

@Riverpod(keepAlive: true)
Stream<ClaudeKey?> claudeKeyStream(Ref ref) {
  // Read at the app root, so before a session it answers rather than throws.
  if (ref.watch(sessionControllerProvider) is! SessionReady) {
    return Stream.value(null);
  }
  return ref.watch(claudeKeyRepositoryProvider).watchKey();
}

/// The household's Claude key, as a plain value: null until the household's
/// row has synced, which a Claude door reads as "ask the server".
@Riverpod(keepAlive: true)
ClaudeKey? claudeKey(Ref ref) => ref.watch(claudeKeyStreamProvider).value;
