// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feast_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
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

/// The feast form's save, through the server.

@ProviderFor(feastSaver)
const feastSaverProvider = FeastSaverProvider._();

/// The feast form's save, through the server.

final class FeastSaverProvider
    extends $FunctionalProvider<FeastSaver, FeastSaver, FeastSaver>
    with $Provider<FeastSaver> {
  /// The feast form's save, through the server.
  const FeastSaverProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastSaverProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastSaverHash();

  @$internal
  @override
  $ProviderElement<FeastSaver> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastSaver create(Ref ref) {
    return feastSaver(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastSaver value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastSaver>(value),
    );
  }
}

String _$feastSaverHash() => r'978860c883ec6e9bf0e4c2bb1d5c21b9a56bf17d';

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

/// This phone's name for itself on a run it asks for: its sync client id,
/// which lasts as long as the install's database.

@ProviderFor(feastDevice)
const feastDeviceProvider = FeastDeviceProvider._();

/// This phone's name for itself on a run it asks for: its sync client id,
/// which lasts as long as the install's database.

final class FeastDeviceProvider
    extends $FunctionalProvider<AsyncValue<String>, String, FutureOr<String>>
    with $FutureModifier<String>, $FutureProvider<String> {
  /// This phone's name for itself on a run it asks for: its sync client id,
  /// which lasts as long as the install's database.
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

/// The runs of this home's feasts, on the server: read, started and
/// answered online, never through sync.

@ProviderFor(feastRunRepository)
const feastRunRepositoryProvider = FeastRunRepositoryProvider._();

/// The runs of this home's feasts, on the server: read, started and
/// answered online, never through sync.

final class FeastRunRepositoryProvider
    extends
        $FunctionalProvider<
          FeastRunRepository,
          FeastRunRepository,
          FeastRunRepository
        >
    with $Provider<FeastRunRepository> {
  /// The runs of this home's feasts, on the server: read, started and
  /// answered online, never through sync.
  const FeastRunRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastRunRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastRunRepositoryHash();

  @$internal
  @override
  $ProviderElement<FeastRunRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FeastRunRepository create(Ref ref) {
    return feastRunRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastRunRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastRunRepository>(value),
    );
  }
}

String _$feastRunRepositoryHash() =>
    r'f5b98b214778858c60a9544f3b4c77fd6863f636';

/// [FeastSyncSignals] over this install's sync status.

@ProviderFor(feastSyncSignals)
const feastSyncSignalsProvider = FeastSyncSignalsProvider._();

/// [FeastSyncSignals] over this install's sync status.

final class FeastSyncSignalsProvider
    extends
        $FunctionalProvider<
          FeastSyncSignals,
          FeastSyncSignals,
          FeastSyncSignals
        >
    with $Provider<FeastSyncSignals> {
  /// [FeastSyncSignals] over this install's sync status.
  const FeastSyncSignalsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'feastSyncSignalsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$feastSyncSignalsHash();

  @$internal
  @override
  $ProviderElement<FeastSyncSignals> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastSyncSignals create(Ref ref) {
    return feastSyncSignals(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastSyncSignals value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastSyncSignals>(value),
    );
  }
}

String _$feastSyncSignalsHash() => r'63927ef48114d5254e9716fd682d396bc26a15c1';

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

String _$feastPlannerHash() => r'131e2c64ef2826f42c0b98955031e455fbe4b16b';
