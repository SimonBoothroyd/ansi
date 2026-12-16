// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feast_planning_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The planning of one feast. Kept alive, so a cook who leaves comes back to
/// the same screen; the run itself lives on the server.

@ProviderFor(FeastPlanningController)
const feastPlanningControllerProvider = FeastPlanningControllerFamily._();

/// The planning of one feast. Kept alive, so a cook who leaves comes back to
/// the same screen; the run itself lives on the server.
final class FeastPlanningControllerProvider
    extends $NotifierProvider<FeastPlanningController, FeastPlanningState> {
  /// The planning of one feast. Kept alive, so a cook who leaves comes back to
  /// the same screen; the run itself lives on the server.
  const FeastPlanningControllerProvider._({
    required FeastPlanningControllerFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastPlanningControllerProvider',
         isAutoDispose: false,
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
  Override overrideWithValue(FeastPlanningState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastPlanningState>(value),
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
    r'61ea21b5662a2c316c38396cff5945554b382bc5';

/// The planning of one feast. Kept alive, so a cook who leaves comes back to
/// the same screen; the run itself lives on the server.

final class FeastPlanningControllerFamily extends $Family
    with
        $ClassFamilyOverride<
          FeastPlanningController,
          FeastPlanningState,
          FeastPlanningState,
          FeastPlanningState,
          String
        > {
  const FeastPlanningControllerFamily._()
    : super(
        retry: null,
        name: r'feastPlanningControllerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// The planning of one feast. Kept alive, so a cook who leaves comes back to
  /// the same screen; the run itself lives on the server.

  FeastPlanningControllerProvider call(String feastId) =>
      FeastPlanningControllerProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastPlanningControllerProvider';
}

/// The planning of one feast. Kept alive, so a cook who leaves comes back to
/// the same screen; the run itself lives on the server.

abstract class _$FeastPlanningController extends $Notifier<FeastPlanningState> {
  late final _$args = ref.$arg as String;
  String get feastId => _$args;

  FeastPlanningState build(String feastId);
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build(_$args);
    final ref = this.ref as $Ref<FeastPlanningState, FeastPlanningState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<FeastPlanningState, FeastPlanningState>,
              FeastPlanningState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
