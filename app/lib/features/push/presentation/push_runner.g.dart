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

String _$pushRunnerHash() => r'd6dc931398b90dabc053896b1abe7918cbd42fed';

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

/// Whether notifications may show on this device, read again each time the
/// app comes back (the cook may have just changed it in the settings).

@ProviderFor(pushNotificationsAllowed)
const pushNotificationsAllowedProvider = PushNotificationsAllowedProvider._();

/// Whether notifications may show on this device, read again each time the
/// app comes back (the cook may have just changed it in the settings).

final class PushNotificationsAllowedProvider
    extends $FunctionalProvider<AsyncValue<bool?>, bool?, FutureOr<bool?>>
    with $FutureModifier<bool?>, $FutureProvider<bool?> {
  /// Whether notifications may show on this device, read again each time the
  /// app comes back (the cook may have just changed it in the settings).
  const PushNotificationsAllowedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushNotificationsAllowedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushNotificationsAllowedHash();

  @$internal
  @override
  $FutureProviderElement<bool?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool?> create(Ref ref) {
    return pushNotificationsAllowed(ref);
  }
}

String _$pushNotificationsAllowedHash() =>
    r'ffe9598203210eb0644077ba95a78e8577adea7f';
