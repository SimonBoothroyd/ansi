// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'push_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Firebase on Android, the push worker in a browser; nothing elsewhere.

@ProviderFor(pushPlatform)
const pushPlatformProvider = PushPlatformProvider._();

/// Firebase on Android, the push worker in a browser; nothing elsewhere.

final class PushPlatformProvider
    extends $FunctionalProvider<PushPlatform, PushPlatform, PushPlatform>
    with $Provider<PushPlatform> {
  /// Firebase on Android, the push worker in a browser; nothing elsewhere.
  const PushPlatformProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushPlatformProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushPlatformHash();

  @$internal
  @override
  $ProviderElement<PushPlatform> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PushPlatform create(Ref ref) {
    return pushPlatform(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushPlatform value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushPlatform>(value),
    );
  }
}

String _$pushPlatformHash() => r'e11a823d8e8d7305471d6c1b38192300740000f0';

@ProviderFor(pushDeviceIdStore)
const pushDeviceIdStoreProvider = PushDeviceIdStoreProvider._();

final class PushDeviceIdStoreProvider
    extends
        $FunctionalProvider<
          PushDeviceIdStore,
          PushDeviceIdStore,
          PushDeviceIdStore
        >
    with $Provider<PushDeviceIdStore> {
  const PushDeviceIdStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushDeviceIdStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushDeviceIdStoreHash();

  @$internal
  @override
  $ProviderElement<PushDeviceIdStore> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PushDeviceIdStore create(Ref ref) {
    return pushDeviceIdStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushDeviceIdStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushDeviceIdStore>(value),
    );
  }
}

String _$pushDeviceIdStoreHash() => r'13da5294ca50aaf18412058471539a323df1c7a5';

/// This home's devices. Read only behind the auth gate.

@ProviderFor(pushDeviceRepository)
const pushDeviceRepositoryProvider = PushDeviceRepositoryProvider._();

/// This home's devices. Read only behind the auth gate.

final class PushDeviceRepositoryProvider
    extends
        $FunctionalProvider<
          PushDeviceRepository,
          PushDeviceRepository,
          PushDeviceRepository
        >
    with $Provider<PushDeviceRepository> {
  /// This home's devices. Read only behind the auth gate.
  const PushDeviceRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushDeviceRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushDeviceRepositoryHash();

  @$internal
  @override
  $ProviderElement<PushDeviceRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PushDeviceRepository create(Ref ref) {
    return pushDeviceRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushDeviceRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushDeviceRepository>(value),
    );
  }
}

String _$pushDeviceRepositoryHash() =>
    r'c4bf70053d5bfc50b340327c3b99a3ea8d7d877d';

/// The home's live devices, with their people's names.

@ProviderFor(pushDevices)
const pushDevicesProvider = PushDevicesProvider._();

/// The home's live devices, with their people's names.

final class PushDevicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<PushDeviceRow>>,
          List<PushDeviceRow>,
          Stream<List<PushDeviceRow>>
        >
    with
        $FutureModifier<List<PushDeviceRow>>,
        $StreamProvider<List<PushDeviceRow>> {
  /// The home's live devices, with their people's names.
  const PushDevicesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushDevicesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushDevicesHash();

  @$internal
  @override
  $StreamProviderElement<List<PushDeviceRow>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<PushDeviceRow>> create(Ref ref) {
    return pushDevices(ref);
  }
}

String _$pushDevicesHash() => r'8cab86571f88c0eb8138b9aeda605b854596187b';
