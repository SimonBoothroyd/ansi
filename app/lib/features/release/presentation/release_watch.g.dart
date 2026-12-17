// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'release_watch.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The release this build was cut from, compiled in (`ANSI_RELEASE`). Blank
/// in a local build, which never checks.

@ProviderFor(runningRelease)
const runningReleaseProvider = RunningReleaseProvider._();

/// The release this build was cut from, compiled in (`ANSI_RELEASE`). Blank
/// in a local build, which never checks.

final class RunningReleaseProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// The release this build was cut from, compiled in (`ANSI_RELEASE`). Blank
  /// in a local build, which never checks.
  const RunningReleaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runningReleaseProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runningReleaseHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return runningRelease(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$runningReleaseHash() => r'64db548c1cee51fd0dde0b2816e40fb66e50e09c';

@ProviderFor(releaseHost)
const releaseHostProvider = ReleaseHostProvider._();

final class ReleaseHostProvider
    extends $FunctionalProvider<ReleaseHost, ReleaseHost, ReleaseHost>
    with $Provider<ReleaseHost> {
  const ReleaseHostProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'releaseHostProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$releaseHostHash();

  @$internal
  @override
  $ProviderElement<ReleaseHost> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ReleaseHost create(Ref ref) {
    return releaseHost(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReleaseHost value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReleaseHost>(value),
    );
  }
}

String _$releaseHostHash() => r'4ac3b84af87821f6b8e24086641d226cca838201';

/// Whether a reload right now loses nothing ([releaseMomentSafe]).

@ProviderFor(releaseSafeMoment)
const releaseSafeMomentProvider = ReleaseSafeMomentProvider._();

/// Whether a reload right now loses nothing ([releaseMomentSafe]).

final class ReleaseSafeMomentProvider
    extends
        $FunctionalProvider<bool Function(), bool Function(), bool Function()>
    with $Provider<bool Function()> {
  /// Whether a reload right now loses nothing ([releaseMomentSafe]).
  const ReleaseSafeMomentProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'releaseSafeMomentProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$releaseSafeMomentHash();

  @$internal
  @override
  $ProviderElement<bool Function()> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool Function() create(Ref ref) {
    return releaseSafeMoment(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool Function()>(value),
    );
  }
}

String _$releaseSafeMomentHash() => r'baf83a64996a5493c8dd872a80fe61c5ce269f09';

@ProviderFor(ReleaseWatch)
const releaseWatchProvider = ReleaseWatchProvider._();

final class ReleaseWatchProvider
    extends $NotifierProvider<ReleaseWatch, ReleaseNotice> {
  const ReleaseWatchProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'releaseWatchProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$releaseWatchHash();

  @$internal
  @override
  ReleaseWatch create() => ReleaseWatch();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReleaseNotice value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReleaseNotice>(value),
    );
  }
}

String _$releaseWatchHash() => r'da53fa2daa6e01c44ac8db1999022695f5f00943';

abstract class _$ReleaseWatch extends $Notifier<ReleaseNotice> {
  ReleaseNotice build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<ReleaseNotice, ReleaseNotice>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ReleaseNotice, ReleaseNotice>,
              ReleaseNotice,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
