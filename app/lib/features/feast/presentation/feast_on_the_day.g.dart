// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feast_on_the_day.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Armed: true. Watch it to arm the feast on this device.

@ProviderFor(FeastOnTheDay)
const feastOnTheDayProvider = FeastOnTheDayFamily._();

/// Armed: true. Watch it to arm the feast on this device.
final class FeastOnTheDayProvider
    extends $NotifierProvider<FeastOnTheDay, bool> {
  /// Armed: true. Watch it to arm the feast on this device.
  const FeastOnTheDayProvider._({
    required FeastOnTheDayFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastOnTheDayProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastOnTheDayHash();

  @override
  String toString() {
    return r'feastOnTheDayProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  FeastOnTheDay create() => FeastOnTheDay();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is FeastOnTheDayProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastOnTheDayHash() => r'8dd81b330d3d49ffb105c43b8d16aac8946375d3';

/// Armed: true. Watch it to arm the feast on this device.

final class FeastOnTheDayFamily extends $Family
    with $ClassFamilyOverride<FeastOnTheDay, bool, bool, bool, String> {
  const FeastOnTheDayFamily._()
    : super(
        retry: null,
        name: r'feastOnTheDayProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// Armed: true. Watch it to arm the feast on this device.

  FeastOnTheDayProvider call(String feastId) =>
      FeastOnTheDayProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastOnTheDayProvider';
}

/// Armed: true. Watch it to arm the feast on this device.

abstract class _$FeastOnTheDay extends $Notifier<bool> {
  late final _$args = ref.$arg as String;
  String get feastId => _$args;

  bool build(String feastId);
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build(_$args);
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
