/// The feast's data layer, wired.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/sync/database.dart';
import '../../../core/sync/session.dart';
import '../../planning/data/planning_providers.dart';
import '../../recipes/data/recipe_providers.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_run.dart';
import 'feast_repository_impl.dart';
import 'feast_run_repository_impl.dart';

part 'feast_providers.g.dart';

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

/// This phone's name for itself on a run it asks for: its sync client id,
/// which lasts as long as the install's database.
@Riverpod(keepAlive: true)
Future<String> feastDevice(Ref ref) =>
    ref.watch(powerSyncDatabaseProvider).getClientId();

/// The runs of this home's feasts: what the server is planning, asked from
/// here by whoever is signed in.
@Riverpod(keepAlive: true)
FeastRunRepository feastRunRepository(Ref ref) => SqliteFeastRunRepository(
  ref.watch(databaseProvider),
  householdId: ref.watch(currentHouseholdIdProvider),
  memberId: ref.watch(currentMemberIdProvider),
  device: () => ref.read(feastDeviceProvider.future),
);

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
    runs: ref.watch(feastRunRepositoryProvider),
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
