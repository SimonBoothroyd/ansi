// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'household_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(householdRepository)
const householdRepositoryProvider = HouseholdRepositoryProvider._();

final class HouseholdRepositoryProvider
    extends
        $FunctionalProvider<
          HouseholdRepository,
          HouseholdRepository,
          HouseholdRepository
        >
    with $Provider<HouseholdRepository> {
  const HouseholdRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$householdRepositoryHash();

  @$internal
  @override
  $ProviderElement<HouseholdRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  HouseholdRepository create(Ref ref) {
    return householdRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HouseholdRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HouseholdRepository>(value),
    );
  }
}

String _$householdRepositoryHash() =>
    r'78786ca51b6473541db5aad9eae4e2aabf16f2d5';

/// The `set_household_week_start` RPC as a function, so the widget that
/// offers the flip can be tested without a Supabase client.

@ProviderFor(flipWeekStart)
const flipWeekStartProvider = FlipWeekStartProvider._();

/// The `set_household_week_start` RPC as a function, so the widget that
/// offers the flip can be tested without a Supabase client.

final class FlipWeekStartProvider
    extends $FunctionalProvider<FlipWeekStart, FlipWeekStart, FlipWeekStart>
    with $Provider<FlipWeekStart> {
  /// The `set_household_week_start` RPC as a function, so the widget that
  /// offers the flip can be tested without a Supabase client.
  const FlipWeekStartProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'flipWeekStartProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$flipWeekStartHash();

  @$internal
  @override
  $ProviderElement<FlipWeekStart> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FlipWeekStart create(Ref ref) {
    return flipWeekStart(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FlipWeekStart value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FlipWeekStart>(value),
    );
  }
}

String _$flipWeekStartHash() => r'466213b8eb799384e5ee8dce86180a1a3ab2098e';

@ProviderFor(weekShapeStream)
const weekShapeStreamProvider = WeekShapeStreamProvider._();

final class WeekShapeStreamProvider
    extends
        $FunctionalProvider<AsyncValue<WeekShape>, WeekShape, Stream<WeekShape>>
    with $FutureModifier<WeekShape>, $StreamProvider<WeekShape> {
  const WeekShapeStreamProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'weekShapeStreamProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$weekShapeStreamHash();

  @$internal
  @override
  $StreamProviderElement<WeekShape> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<WeekShape> create(Ref ref) {
    return weekShapeStream(ref);
  }
}

String _$weekShapeStreamHash() => r'56784cfaf9e44624687be6c0311b04c55ba699a6';

/// The household's week shape, as a plain value. Monday until the row
/// arrives, or while the database cannot be reached.

@ProviderFor(weekShape)
const weekShapeProvider = WeekShapeProvider._();

/// The household's week shape, as a plain value. Monday until the row
/// arrives, or while the database cannot be reached.

final class WeekShapeProvider
    extends $FunctionalProvider<WeekShape, WeekShape, WeekShape>
    with $Provider<WeekShape> {
  /// The household's week shape, as a plain value. Monday until the row
  /// arrives, or while the database cannot be reached.
  const WeekShapeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'weekShapeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$weekShapeHash();

  @$internal
  @override
  $ProviderElement<WeekShape> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  WeekShape create(Ref ref) {
    return weekShape(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WeekShape value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WeekShape>(value),
    );
  }
}

String _$weekShapeHash() => r'859c52bcd409af23cd6e091143c439bb385c513d';

@ProviderFor(householdCurrencyStream)
const householdCurrencyStreamProvider = HouseholdCurrencyStreamProvider._();

final class HouseholdCurrencyStreamProvider
    extends
        $FunctionalProvider<AsyncValue<Currency>, Currency, Stream<Currency>>
    with $FutureModifier<Currency>, $StreamProvider<Currency> {
  const HouseholdCurrencyStreamProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdCurrencyStreamProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$householdCurrencyStreamHash();

  @$internal
  @override
  $StreamProviderElement<Currency> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Currency> create(Ref ref) {
    return householdCurrencyStream(ref);
  }
}

String _$householdCurrencyStreamHash() =>
    r'59a408ce4045738e59d2e1b5a9e8481a0300b139';

/// The household's currency, as a plain value. USD until the row arrives.
/// The app root copies it into [moneyCurrency].

@ProviderFor(householdCurrency)
const householdCurrencyProvider = HouseholdCurrencyProvider._();

/// The household's currency, as a plain value. USD until the row arrives.
/// The app root copies it into [moneyCurrency].

final class HouseholdCurrencyProvider
    extends $FunctionalProvider<Currency, Currency, Currency>
    with $Provider<Currency> {
  /// The household's currency, as a plain value. USD until the row arrives.
  /// The app root copies it into [moneyCurrency].
  const HouseholdCurrencyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdCurrencyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$householdCurrencyHash();

  @$internal
  @override
  $ProviderElement<Currency> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Currency create(Ref ref) {
    return householdCurrency(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Currency value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Currency>(value),
    );
  }
}

String _$householdCurrencyHash() => r'ec48388707fb26f2bf2a2381c520a66e3c2062c0';

/// The household functions (0062) as one call, so a test can fake them.

@ProviderFor(householdRpc)
const householdRpcProvider = HouseholdRpcProvider._();

/// The household functions (0062) as one call, so a test can fake them.

final class HouseholdRpcProvider
    extends $FunctionalProvider<HouseholdRpc, HouseholdRpc, HouseholdRpc>
    with $Provider<HouseholdRpc> {
  /// The household functions (0062) as one call, so a test can fake them.
  const HouseholdRpcProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdRpcProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$householdRpcHash();

  @$internal
  @override
  $ProviderElement<HouseholdRpc> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  HouseholdRpc create(Ref ref) {
    return householdRpc(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HouseholdRpc value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HouseholdRpc>(value),
    );
  }
}

String _$householdRpcHash() => r'f885d14d5e1fe47d669e1bfe344ee7b3d75ccff1';

@ProviderFor(householdsRepository)
const householdsRepositoryProvider = HouseholdsRepositoryProvider._();

final class HouseholdsRepositoryProvider
    extends
        $FunctionalProvider<
          HouseholdsRepository,
          HouseholdsRepository,
          HouseholdsRepository
        >
    with $Provider<HouseholdsRepository> {
  const HouseholdsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$householdsRepositoryHash();

  @$internal
  @override
  $ProviderElement<HouseholdsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  HouseholdsRepository create(Ref ref) {
    return householdsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HouseholdsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HouseholdsRepository>(value),
    );
  }
}

String _$householdsRepositoryHash() =>
    r'2e4c44729b3e37ac1a18ca00497e856e3bf34ca8';

/// Every household the person is in, from the server. Fetched when Account
/// opens; an error is "offline" to its reader.

@ProviderFor(myHouseholds)
const myHouseholdsProvider = MyHouseholdsProvider._();

/// Every household the person is in, from the server. Fetched when Account
/// opens; an error is "offline" to its reader.

final class MyHouseholdsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<HouseholdChoice>>,
          List<HouseholdChoice>,
          FutureOr<List<HouseholdChoice>>
        >
    with
        $FutureModifier<List<HouseholdChoice>>,
        $FutureProvider<List<HouseholdChoice>> {
  /// Every household the person is in, from the server. Fetched when Account
  /// opens; an error is "offline" to its reader.
  const MyHouseholdsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myHouseholdsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myHouseholdsHash();

  @$internal
  @override
  $FutureProviderElement<List<HouseholdChoice>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<HouseholdChoice>> create(Ref ref) {
    return myHouseholds(ref);
  }
}

String _$myHouseholdsHash() => r'd302573a7207f734e636dab981424ff9a58589b8';
