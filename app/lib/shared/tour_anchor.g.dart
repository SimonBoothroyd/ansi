// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tour_anchor.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(tourAnchors)
const tourAnchorsProvider = TourAnchorsProvider._();

final class TourAnchorsProvider
    extends
        $FunctionalProvider<
          TourAnchorRegistry,
          TourAnchorRegistry,
          TourAnchorRegistry
        >
    with $Provider<TourAnchorRegistry> {
  const TourAnchorsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'tourAnchorsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$tourAnchorsHash();

  @$internal
  @override
  $ProviderElement<TourAnchorRegistry> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  TourAnchorRegistry create(Ref ref) {
    return tourAnchors(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TourAnchorRegistry value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TourAnchorRegistry>(value),
    );
  }
}

String _$tourAnchorsHash() => r'994be66cffd7963cc292b21a399bb43f6deef5cd';
