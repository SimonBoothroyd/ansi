/// The feast's data layer, wired.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/sync/database.dart';
import '../../../core/sync/session.dart';
import '../domain/feast_breakdown_repository.dart';
import '../domain/feast_breakdowns.dart';
import '../domain/feast_relay.dart';
import 'feast_breakdown_repository_impl.dart';
import 'remote_feast_relay.dart';

part 'feast_providers.g.dart';

/// The `feast` edge function when Supabase is configured. Unconfigured, it
/// says so rather than pretending to plan. Tests override this with a fake.
@Riverpod(keepAlive: true)
FeastRelay feastRelay(Ref ref) {
  if (!Env.isConfigured) return const _UnconfiguredFeast();
  return EdgeFeastRelay(functions: ref.watch(supabaseClientProvider).functions);
}

/// The household's breakdown cache: filed under its cookbook id, like the
/// recipes it is read from, so every home of the household shares it.
@Riverpod(keepAlive: true)
FeastBreakdownRepository feastBreakdownRepository(Ref ref) =>
    SqliteFeastBreakdownRepository(
      ref.watch(databaseProvider),
      householdId: ref.watch(currentCookbookIdProvider),
    );

/// A meal's recipes broken down, from the cache where it can be.
@Riverpod(keepAlive: true)
FeastBreakdowns feastBreakdowns(Ref ref) => FeastBreakdowns(
  cache: ref.watch(feastBreakdownRepositoryProvider),
  relay: ref.watch(feastRelayProvider),
);

class _UnconfiguredFeast implements FeastRelay {
  const _UnconfiguredFeast();

  @override
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe) async =>
      throw const FeastException(
        'The feast planner needs the cloud, and this build is not connected '
        'to it',
      );
}
