// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(supabaseClient)
const supabaseClientProvider = SupabaseClientProvider._();

final class SupabaseClientProvider
    extends $FunctionalProvider<SupabaseClient, SupabaseClient, SupabaseClient>
    with $Provider<SupabaseClient> {
  const SupabaseClientProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'supabaseClientProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$supabaseClientHash();

  @$internal
  @override
  $ProviderElement<SupabaseClient> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SupabaseClient create(Ref ref) {
    return supabaseClient(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SupabaseClient value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SupabaseClient>(value),
    );
  }
}

String _$supabaseClientHash() => r'3db2a4c212c7f24cea9810e376225aa1a6cab012';

/// Calls the idempotent `ensure_onboarded` RPC and returns the household id.
/// A provider so tests can fake the network boundary.

@ProviderFor(ensureOnboarded)
const ensureOnboardedProvider = EnsureOnboardedProvider._();

/// Calls the idempotent `ensure_onboarded` RPC and returns the household id.
/// A provider so tests can fake the network boundary.

final class EnsureOnboardedProvider
    extends
        $FunctionalProvider<
          Future<String> Function(),
          Future<String> Function(),
          Future<String> Function()
        >
    with $Provider<Future<String> Function()> {
  /// Calls the idempotent `ensure_onboarded` RPC and returns the household id.
  /// A provider so tests can fake the network boundary.
  const EnsureOnboardedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ensureOnboardedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ensureOnboardedHash();

  @$internal
  @override
  $ProviderElement<Future<String> Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<String> Function() create(Ref ref) {
    return ensureOnboarded(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<String> Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<String> Function()>(value),
    );
  }
}

String _$ensureOnboardedHash() => r'80e8a8971134fd0ce35e1caa057e12c23aee438e';

@ProviderFor(householdCache)
const householdCacheProvider = HouseholdCacheProvider._();

final class HouseholdCacheProvider
    extends $FunctionalProvider<HouseholdCache, HouseholdCache, HouseholdCache>
    with $Provider<HouseholdCache> {
  const HouseholdCacheProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'householdCacheProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$householdCacheHash();

  @$internal
  @override
  $ProviderElement<HouseholdCache> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  HouseholdCache create(Ref ref) {
    return householdCache(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HouseholdCache value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HouseholdCache>(value),
    );
  }
}

String _$householdCacheHash() => r'2e24f43025c30067c2c90a8104d8e5ce353e755b';

/// How long [SessionController.switchHousehold] waits for this phone's writes
/// to upload before refusing. A provider so tests can shorten it.

@ProviderFor(switchUploadWait)
const switchUploadWaitProvider = SwitchUploadWaitProvider._();

/// How long [SessionController.switchHousehold] waits for this phone's writes
/// to upload before refusing. A provider so tests can shorten it.

final class SwitchUploadWaitProvider
    extends $FunctionalProvider<Duration, Duration, Duration>
    with $Provider<Duration> {
  /// How long [SessionController.switchHousehold] waits for this phone's writes
  /// to upload before refusing. A provider so tests can shorten it.
  const SwitchUploadWaitProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'switchUploadWaitProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$switchUploadWaitHash();

  @$internal
  @override
  $ProviderElement<Duration> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Duration create(Ref ref) {
    return switchUploadWait(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Duration value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Duration>(value),
    );
  }
}

String _$switchUploadWaitHash() => r'f0493d00aac32c52056fc133d5fb08998ae3a54f';

/// Builds the connector PowerSync syncs through, which is also what a follow
/// uploads through by hand. A provider so tests can fake the server.

@ProviderFor(syncConnector)
const syncConnectorProvider = SyncConnectorProvider._();

/// Builds the connector PowerSync syncs through, which is also what a follow
/// uploads through by hand. A provider so tests can fake the server.

final class SyncConnectorProvider
    extends
        $FunctionalProvider<
          PowerSyncBackendConnector Function(),
          PowerSyncBackendConnector Function(),
          PowerSyncBackendConnector Function()
        >
    with $Provider<PowerSyncBackendConnector Function()> {
  /// Builds the connector PowerSync syncs through, which is also what a follow
  /// uploads through by hand. A provider so tests can fake the server.
  const SyncConnectorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncConnectorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncConnectorHash();

  @$internal
  @override
  $ProviderElement<PowerSyncBackendConnector Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PowerSyncBackendConnector Function() create(Ref ref) {
    return syncConnector(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PowerSyncBackendConnector Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<PowerSyncBackendConnector Function()>(value),
    );
  }
}

String _$syncConnectorHash() => r'390a540824232ae63ea0c666b2c923cff905f9e5';

/// How long a follow that could not finish (no network, or an upload that
/// would not go) waits before trying again. A provider so tests can drive it.

@ProviderFor(followRetry)
const followRetryProvider = FollowRetryProvider._();

/// How long a follow that could not finish (no network, or an upload that
/// would not go) waits before trying again. A provider so tests can drive it.

final class FollowRetryProvider
    extends $FunctionalProvider<Duration, Duration, Duration>
    with $Provider<Duration> {
  /// How long a follow that could not finish (no network, or an upload that
  /// would not go) waits before trying again. A provider so tests can drive it.
  const FollowRetryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'followRetryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$followRetryHash();

  @$internal
  @override
  $ProviderElement<Duration> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Duration create(Ref ref) {
    return followRetry(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Duration value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Duration>(value),
    );
  }
}

String _$followRetryHash() => r'08ab5a55f174a6b00f302bdd68f8d806caadaa69';

@ProviderFor(SessionController)
const sessionControllerProvider = SessionControllerProvider._();

final class SessionControllerProvider
    extends $NotifierProvider<SessionController, SessionState> {
  const SessionControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionControllerHash();

  @$internal
  @override
  SessionController create() => SessionController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionState>(value),
    );
  }
}

String _$sessionControllerHash() => r'5d619aae62f12003effdbb29819ceb0b7417181d';

abstract class _$SessionController extends $Notifier<SessionState> {
  SessionState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<SessionState, SessionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SessionState, SessionState>,
              SessionState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}

/// The household every repository write is scoped to. Read only behind the auth
/// gate — throws before a session is ready.

@ProviderFor(currentHouseholdId)
const currentHouseholdIdProvider = CurrentHouseholdIdProvider._();

/// The household every repository write is scoped to. Read only behind the auth
/// gate — throws before a session is ready.

final class CurrentHouseholdIdProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// The household every repository write is scoped to. Read only behind the auth
  /// gate — throws before a session is ready.
  const CurrentHouseholdIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentHouseholdIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentHouseholdIdHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return currentHouseholdId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$currentHouseholdIdHash() =>
    r'7087d03830015ee18da598f5f169a8d41ebb0f56';

/// The cookbook every recipe, book and ingredient write is filed under: the
/// household's own id unless it shares another's (0062). Read only behind
/// the auth gate, like [currentHouseholdId].

@ProviderFor(currentCookbookId)
const currentCookbookIdProvider = CurrentCookbookIdProvider._();

/// The cookbook every recipe, book and ingredient write is filed under: the
/// household's own id unless it shares another's (0062). Read only behind
/// the auth gate, like [currentHouseholdId].

final class CurrentCookbookIdProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// The cookbook every recipe, book and ingredient write is filed under: the
  /// household's own id unless it shares another's (0062). Read only behind
  /// the auth gate, like [currentHouseholdId].
  const CurrentCookbookIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentCookbookIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentCookbookIdHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return currentCookbookId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$currentCookbookIdHash() => r'bd7af467a5c2ede1b2c7c56aff4aa74d2f105e0f';

/// The member signed in on this phone, live: re-read on every token issue, so
/// a session from before the claim existed picks it up at its next refresh.
/// Null with no session, no claim yet, or no cloud.

@ProviderFor(currentMemberIdStream)
const currentMemberIdStreamProvider = CurrentMemberIdStreamProvider._();

/// The member signed in on this phone, live: re-read on every token issue, so
/// a session from before the claim existed picks it up at its next refresh.
/// Null with no session, no claim yet, or no cloud.

final class CurrentMemberIdStreamProvider
    extends $FunctionalProvider<AsyncValue<String?>, String?, Stream<String?>>
    with $FutureModifier<String?>, $StreamProvider<String?> {
  /// The member signed in on this phone, live: re-read on every token issue, so
  /// a session from before the claim existed picks it up at its next refresh.
  /// Null with no session, no claim yet, or no cloud.
  const CurrentMemberIdStreamProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentMemberIdStreamProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentMemberIdStreamHash();

  @$internal
  @override
  $StreamProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<String?> create(Ref ref) {
    return currentMemberIdStream(ref);
  }
}

String _$currentMemberIdStreamHash() =>
    r'4cdd8aa607ea5733968fb612410d08bb92da2faa';

/// [currentMemberIdStream] as a plain value: who "I" am on this phone, or null
/// while that is not known — then nothing offers to tick for anyone.

@ProviderFor(currentMemberId)
const currentMemberIdProvider = CurrentMemberIdProvider._();

/// [currentMemberIdStream] as a plain value: who "I" am on this phone, or null
/// while that is not known — then nothing offers to tick for anyone.

final class CurrentMemberIdProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// [currentMemberIdStream] as a plain value: who "I" am on this phone, or null
  /// while that is not known — then nothing offers to tick for anyone.
  const CurrentMemberIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentMemberIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentMemberIdHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return currentMemberId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$currentMemberIdHash() => r'a33ac336568eedaada05ecf21260df6b249af921';
