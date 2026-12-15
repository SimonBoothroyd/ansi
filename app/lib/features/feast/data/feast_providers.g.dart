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
