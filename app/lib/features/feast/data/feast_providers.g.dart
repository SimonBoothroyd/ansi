// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feast_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The `feast` edge function when Supabase is configured. Unconfigured, it
/// says so rather than pretending to plan. Tests override this with a fake.

@ProviderFor(feastRelay)
const feastRelayProvider = FeastRelayProvider._();

/// The `feast` edge function when Supabase is configured. Unconfigured, it
/// says so rather than pretending to plan. Tests override this with a fake.

final class FeastRelayProvider
    extends $FunctionalProvider<FeastRelay, FeastRelay, FeastRelay>
    with $Provider<FeastRelay> {
  /// The `feast` edge function when Supabase is configured. Unconfigured, it
  /// says so rather than pretending to plan. Tests override this with a fake.
  const FeastRelayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastRelayProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastRelayHash();

  @$internal
  @override
  $ProviderElement<FeastRelay> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastRelay create(Ref ref) {
    return feastRelay(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastRelay value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastRelay>(value),
    );
  }
}

String _$feastRelayHash() => r'fc2f0137b25d0772539a8e6430acbf78ffc690af';

/// The household's breakdown cache: filed under its cookbook id, like the
/// recipes it is read from, so every home of the household shares it.

@ProviderFor(feastBreakdownRepository)
const feastBreakdownRepositoryProvider = FeastBreakdownRepositoryProvider._();

/// The household's breakdown cache: filed under its cookbook id, like the
/// recipes it is read from, so every home of the household shares it.

final class FeastBreakdownRepositoryProvider
    extends
        $FunctionalProvider<
          FeastBreakdownRepository,
          FeastBreakdownRepository,
          FeastBreakdownRepository
        >
    with $Provider<FeastBreakdownRepository> {
  /// The household's breakdown cache: filed under its cookbook id, like the
  /// recipes it is read from, so every home of the household shares it.
  const FeastBreakdownRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastBreakdownRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastBreakdownRepositoryHash();

  @$internal
  @override
  $ProviderElement<FeastBreakdownRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FeastBreakdownRepository create(Ref ref) {
    return feastBreakdownRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastBreakdownRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastBreakdownRepository>(value),
    );
  }
}

String _$feastBreakdownRepositoryHash() =>
    r'8ecb40197494366b6d693eabf1aa9bfd4484b96a';

/// A meal's recipes broken down, from the cache where it can be.

@ProviderFor(feastBreakdowns)
const feastBreakdownsProvider = FeastBreakdownsProvider._();

/// A meal's recipes broken down, from the cache where it can be.

final class FeastBreakdownsProvider
    extends
        $FunctionalProvider<FeastBreakdowns, FeastBreakdowns, FeastBreakdowns>
    with $Provider<FeastBreakdowns> {
  /// A meal's recipes broken down, from the cache where it can be.
  const FeastBreakdownsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastBreakdownsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastBreakdownsHash();

  @$internal
  @override
  $ProviderElement<FeastBreakdowns> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastBreakdowns create(Ref ref) {
    return feastBreakdowns(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastBreakdowns value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastBreakdowns>(value),
    );
  }
}

String _$feastBreakdownsHash() => r'622f7595ab62771bf746674a911c3377ea279c29';

/// This home's feasts and their plans.

@ProviderFor(feastRepository)
const feastRepositoryProvider = FeastRepositoryProvider._();

/// This home's feasts and their plans.

final class FeastRepositoryProvider
    extends
        $FunctionalProvider<FeastRepository, FeastRepository, FeastRepository>
    with $Provider<FeastRepository> {
  /// This home's feasts and their plans.
  const FeastRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastRepositoryHash();

  @$internal
  @override
  $ProviderElement<FeastRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastRepository create(Ref ref) {
    return feastRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastRepository>(value),
    );
  }
}

String _$feastRepositoryHash() => r'1da68a3c87ce9145cec8ddfb09339fabcf67cfbd';

/// This home's kitchen.

@ProviderFor(homeKitchenRepository)
const homeKitchenRepositoryProvider = HomeKitchenRepositoryProvider._();

/// This home's kitchen.

final class HomeKitchenRepositoryProvider
    extends
        $FunctionalProvider<
          HomeKitchenRepository,
          HomeKitchenRepository,
          HomeKitchenRepository
        >
    with $Provider<HomeKitchenRepository> {
  /// This home's kitchen.
  const HomeKitchenRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeKitchenRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeKitchenRepositoryHash();

  @$internal
  @override
  $ProviderElement<HomeKitchenRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  HomeKitchenRepository create(Ref ref) {
    return homeKitchenRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HomeKitchenRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HomeKitchenRepository>(value),
    );
  }
}

String _$homeKitchenRepositoryHash() =>
    r'0bd00db992116f9cee40602da6480d424e5f9a8b';

/// Each feast's planning conversation, kept on this phone.

@ProviderFor(feastConversationStore)
const feastConversationStoreProvider = FeastConversationStoreProvider._();

/// Each feast's planning conversation, kept on this phone.

final class FeastConversationStoreProvider
    extends
        $FunctionalProvider<
          FeastConversationStore,
          FeastConversationStore,
          FeastConversationStore
        >
    with $Provider<FeastConversationStore> {
  /// Each feast's planning conversation, kept on this phone.
  const FeastConversationStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastConversationStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastConversationStoreHash();

  @$internal
  @override
  $ProviderElement<FeastConversationStore> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FeastConversationStore create(Ref ref) {
    return feastConversationStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastConversationStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastConversationStore>(value),
    );
  }
}

String _$feastConversationStoreHash() =>
    r'dbf0abeebc51377a85687e94bb96a674beeaae78';

/// This phone's name for itself on the under-way marker: its sync client
/// id, which lasts as long as the install's database.

@ProviderFor(feastDevice)
const feastDeviceProvider = FeastDeviceProvider._();

/// This phone's name for itself on the under-way marker: its sync client
/// id, which lasts as long as the install's database.

final class FeastDeviceProvider
    extends $FunctionalProvider<AsyncValue<String>, String, FutureOr<String>>
    with $FutureModifier<String>, $FutureProvider<String> {
  /// This phone's name for itself on the under-way marker: its sync client
  /// id, which lasts as long as the install's database.
  const FeastDeviceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastDeviceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastDeviceHash();

  @$internal
  @override
  $FutureProviderElement<String> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<String> create(Ref ref) {
    return feastDevice(ref);
  }
}

String _$feastDeviceHash() => r'74076b2f67a5eef10f78057a58cc7257893b110b';

/// The feast planner, wired to this home, this phone and whoever is signed
/// in.

@ProviderFor(feastPlanner)
const feastPlannerProvider = FeastPlannerProvider._();

/// The feast planner, wired to this home, this phone and whoever is signed
/// in.

final class FeastPlannerProvider
    extends
        $FunctionalProvider<
          AsyncValue<FeastPlanner>,
          FeastPlanner,
          FutureOr<FeastPlanner>
        >
    with $FutureModifier<FeastPlanner>, $FutureProvider<FeastPlanner> {
  /// The feast planner, wired to this home, this phone and whoever is signed
  /// in.
  const FeastPlannerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastPlannerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastPlannerHash();

  @$internal
  @override
  $FutureProviderElement<FeastPlanner> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<FeastPlanner> create(Ref ref) {
    return feastPlanner(ref);
  }
}

String _$feastPlannerHash() => r'b5d70d2b892846ca73bc5550cd46c6e92e96467b';
