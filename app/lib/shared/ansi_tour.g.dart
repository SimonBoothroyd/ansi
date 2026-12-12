// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ansi_tour.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The tour on screen, or null. One at a time: a second [start] replaces the
/// first without calling its end.

@ProviderFor(AnsiTour)
const ansiTourProvider = AnsiTourProvider._();

/// The tour on screen, or null. One at a time: a second [start] replaces the
/// first without calling its end.
final class AnsiTourProvider extends $NotifierProvider<AnsiTour, AnsiTourRun?> {
  /// The tour on screen, or null. One at a time: a second [start] replaces the
  /// first without calling its end.
  const AnsiTourProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ansiTourProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ansiTourHash();

  @$internal
  @override
  AnsiTour create() => AnsiTour();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AnsiTourRun? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AnsiTourRun?>(value),
    );
  }
}

String _$ansiTourHash() => r'a4560c8feb3a6119ef88972a3f55c58f9e2cccb4';

/// The tour on screen, or null. One at a time: a second [start] replaces the
/// first without calling its end.

abstract class _$AnsiTour extends $Notifier<AnsiTourRun?> {
  AnsiTourRun? build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<AnsiTourRun?, AnsiTourRun?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AnsiTourRun?, AnsiTourRun?>,
              AnsiTourRun?,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
