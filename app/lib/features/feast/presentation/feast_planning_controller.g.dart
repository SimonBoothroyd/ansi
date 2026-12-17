// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feast_planning_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The planning of one feast, read from the server for as long as a screen
/// shows it. Shared by the planning screen, the feast form and the
/// take-off sheet, so they agree.

@ProviderFor(FeastPlanningController)
const feastPlanningControllerProvider = FeastPlanningControllerFamily._();

/// The planning of one feast, read from the server for as long as a screen
/// shows it. Shared by the planning screen, the feast form and the
/// take-off sheet, so they agree.
final class FeastPlanningControllerProvider
    extends $NotifierProvider<FeastPlanningController, FeastPlanningScreen> {
  /// The planning of one feast, read from the server for as long as a screen
  /// shows it. Shared by the planning screen, the feast form and the
  /// take-off sheet, so they agree.
  const FeastPlanningControllerProvider._({
    required FeastPlanningControllerFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastPlanningControllerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastPlanningControllerHash();

  @override
  String toString() {
    return r'feastPlanningControllerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  FeastPlanningController create() => FeastPlanningController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastPlanningScreen value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastPlanningScreen>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is FeastPlanningControllerProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastPlanningControllerHash() =>
    r'2418e104ac9df97c1cb7f1dc59f58622332dc712';

/// The planning of one feast, read from the server for as long as a screen
/// shows it. Shared by the planning screen, the feast form and the
/// take-off sheet, so they agree.

final class FeastPlanningControllerFamily extends $Family
    with
        $ClassFamilyOverride<
          FeastPlanningController,
          FeastPlanningScreen,
          FeastPlanningScreen,
          FeastPlanningScreen,
          String
        > {
  const FeastPlanningControllerFamily._()
    : super(
        retry: null,
        name: r'feastPlanningControllerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The planning of one feast, read from the server for as long as a screen
  /// shows it. Shared by the planning screen, the feast form and the
  /// take-off sheet, so they agree.

  FeastPlanningControllerProvider call(String feastId) =>
      FeastPlanningControllerProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastPlanningControllerProvider';
}

/// The planning of one feast, read from the server for as long as a screen
/// shows it. Shared by the planning screen, the feast form and the
/// take-off sheet, so they agree.

abstract class _$FeastPlanningController
    extends $Notifier<FeastPlanningScreen> {
  late final _$args = ref.$arg as String;
  String get feastId => _$args;

  FeastPlanningScreen build(String feastId);
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build(_$args);
    final ref = this.ref as $Ref<FeastPlanningScreen, FeastPlanningScreen>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<FeastPlanningScreen, FeastPlanningScreen>,
              FeastPlanningScreen,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
