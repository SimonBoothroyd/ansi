// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'push_runner.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(PushRunner)
const pushRunnerProvider = PushRunnerProvider._();

final class PushRunnerProvider extends $NotifierProvider<PushRunner, PushHere> {
  const PushRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushRunnerHash();

  @$internal
  @override
  PushRunner create() => PushRunner();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushHere value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushHere>(value),
    );
  }
}

String _$pushRunnerHash() => r'19cb277cbd2584e8e87ff3bb477ebc09d5606b99';

abstract class _$PushRunner extends $Notifier<PushHere> {
  PushHere build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<PushHere, PushHere>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PushHere, PushHere>,
              PushHere,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
