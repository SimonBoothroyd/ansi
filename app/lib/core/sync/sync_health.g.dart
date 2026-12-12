// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_health.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// When this phone's hand upload began failing while it follows a move
/// (`session.dart`), or null. PowerSync is disconnected then, so its own
/// `uploadError` says nothing, and this is the stall clock instead.

@ProviderFor(FollowUploadFailing)
const followUploadFailingProvider = FollowUploadFailingProvider._();

/// When this phone's hand upload began failing while it follows a move
/// (`session.dart`), or null. PowerSync is disconnected then, so its own
/// `uploadError` says nothing, and this is the stall clock instead.
final class FollowUploadFailingProvider
    extends $NotifierProvider<FollowUploadFailing, DateTime?> {
  /// When this phone's hand upload began failing while it follows a move
  /// (`session.dart`), or null. PowerSync is disconnected then, so its own
  /// `uploadError` says nothing, and this is the stall clock instead.
  const FollowUploadFailingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'followUploadFailingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$followUploadFailingHash();

  @$internal
  @override
  FollowUploadFailing create() => FollowUploadFailing();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DateTime? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DateTime?>(value),
    );
  }
}

String _$followUploadFailingHash() =>
    r'b4985d1b2ecb7fa2873b2206834d19027d255a14';

/// When this phone's hand upload began failing while it follows a move
/// (`session.dart`), or null. PowerSync is disconnected then, so its own
/// `uploadError` says nothing, and this is the stall clock instead.

abstract class _$FollowUploadFailing extends $Notifier<DateTime?> {
  DateTime? build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<DateTime?, DateTime?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DateTime?, DateTime?>,
              DateTime?,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}

/// The app's single answer to "are my changes getting through?". Keep-alive
/// so the "since" timestamp survives a tab switch.

@ProviderFor(syncHealth)
const syncHealthProvider = SyncHealthProvider._();

/// The app's single answer to "are my changes getting through?". Keep-alive
/// so the "since" timestamp survives a tab switch.

final class SyncHealthProvider
    extends
        $FunctionalProvider<
          AsyncValue<SyncHealth>,
          SyncHealth,
          Stream<SyncHealth>
        >
    with $FutureModifier<SyncHealth>, $StreamProvider<SyncHealth> {
  /// The app's single answer to "are my changes getting through?". Keep-alive
  /// so the "since" timestamp survives a tab switch.
  const SyncHealthProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncHealthProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncHealthHash();

  @$internal
  @override
  $StreamProviderElement<SyncHealth> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<SyncHealth> create(Ref ref) {
    return syncHealth(ref);
  }
}

String _$syncHealthHash() => r'fea3961094f868d1ce04e5bf09a033863799e3af';

/// Whether the sync connection is live right now.
///
/// Not a health state and never rendered as one. It exists for the one
/// control that needs the server: changing the household's week start. Leads
/// with the current status, then follows every change.

@ProviderFor(serverReachable)
const serverReachableProvider = ServerReachableProvider._();

/// Whether the sync connection is live right now.
///
/// Not a health state and never rendered as one. It exists for the one
/// control that needs the server: changing the household's week start. Leads
/// with the current status, then follows every change.

final class ServerReachableProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, Stream<bool>>
    with $FutureModifier<bool>, $StreamProvider<bool> {
  /// Whether the sync connection is live right now.
  ///
  /// Not a health state and never rendered as one. It exists for the one
  /// control that needs the server: changing the household's week start. Leads
  /// with the current status, then follows every change.
  const ServerReachableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'serverReachableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$serverReachableHash();

  @$internal
  @override
  $StreamProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<bool> create(Ref ref) {
    return serverReachable(ref);
  }
}

String _$serverReachableHash() => r'682208e56a780cb09ceca0e47117c4d71b5f0560';
