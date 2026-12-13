// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tour_seen_store.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(tourSeenStore)
const tourSeenStoreProvider = TourSeenStoreProvider._();

final class TourSeenStoreProvider
    extends $FunctionalProvider<TourSeenStore, TourSeenStore, TourSeenStore>
    with $Provider<TourSeenStore> {
  const TourSeenStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'tourSeenStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$tourSeenStoreHash();

  @$internal
  @override
  $ProviderElement<TourSeenStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  TourSeenStore create(Ref ref) {
    return tourSeenStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TourSeenStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TourSeenStore>(value),
    );
  }
}

String _$tourSeenStoreHash() => r'c4ac61af5213191a551f8f6d5adcb1ee4888bc3f';
