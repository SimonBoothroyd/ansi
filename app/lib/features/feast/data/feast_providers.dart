/// The feast's data layer, wired.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/config/env.dart';
import '../../../core/sync/database.dart';
import '../../../core/sync/session.dart';
import '../../planning/data/planning_providers.dart';
import '../../recipes/data/recipe_providers.dart';
import '../domain/feast_breakdown_repository.dart';
import '../domain/feast_breakdowns.dart';
import '../domain/feast_collation.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_relay.dart';
import '../domain/feast_repository.dart';
import 'feast_breakdown_repository_impl.dart';
import 'feast_conversation_store_impl.dart';
import 'feast_repository_impl.dart';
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

/// This home's feasts and their plans.
@Riverpod(keepAlive: true)
FeastRepository feastRepository(Ref ref) => SqliteFeastRepository(
  ref.watch(databaseProvider),
  householdId: ref.watch(currentHouseholdIdProvider),
);

/// This home's kitchen.
@Riverpod(keepAlive: true)
HomeKitchenRepository homeKitchenRepository(Ref ref) =>
    SqliteHomeKitchenRepository(
      ref.watch(databaseProvider),
      householdId: ref.watch(currentHouseholdIdProvider),
    );

/// Each feast's planning conversation, kept on this phone.
@Riverpod(keepAlive: true)
FeastConversationStore feastConversationStore(Ref ref) =>
    SqliteFeastConversationStore(ref.watch(databaseProvider));

/// This phone's name for itself on the under-way marker: its sync client
/// id, which lasts as long as the install's database.
@Riverpod(keepAlive: true)
Future<String> feastDevice(Ref ref) =>
    ref.watch(powerSyncDatabaseProvider).getClientId();

/// The feast planner, wired to this home, this phone and whoever is signed
/// in.
@Riverpod(keepAlive: true)
Future<FeastPlanner> feastPlanner(Ref ref) async {
  final recipes = ref.watch(recipeRepositoryProvider);
  final variants = ref.watch(weekVariantRepositoryProvider);
  final planning = ref.watch(planningRepositoryProvider);
  return FeastPlanner(
    feasts: ref.watch(feastRepositoryProvider),
    kitchens: ref.watch(homeKitchenRepositoryProvider),
    breakdowns: ref.watch(feastBreakdownsProvider),
    store: ref.watch(feastConversationStoreProvider),
    relay: ref.watch(feastRelayProvider),
    sources: FeastPlannerSources(
      recipe: (id) => recipes.watchRecipe(id).first,
      overrides: (weekStart) => variants.watchWeekOverrides(weekStart).first,
      memberNames: () async => {
        for (final m in await planning.watchMembers().first)
          m.id: m.displayName,
      },
    ),
    device: await ref.watch(feastDeviceProvider.future),
    memberId: ref.watch(currentMemberIdProvider),
  );
}

class _UnconfiguredFeast implements FeastRelay {
  const _UnconfiguredFeast();

  static const _offline = FeastException(
    'The feast planner needs the cloud, and this build is not connected to it',
  );

  @override
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe) async =>
      throw _offline;

  @override
  Future<FeastCollateReply> collate(
    List<Map<String, Object?>> messages, {
    required int round,
  }) async => throw _offline;
}
