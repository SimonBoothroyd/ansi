// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feast_view_models.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The feasts of the week beginning [weekStart].

@ProviderFor(weekFeasts)
const weekFeastsProvider = WeekFeastsFamily._();

/// The feasts of the week beginning [weekStart].

final class WeekFeastsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Feast>>,
          List<Feast>,
          Stream<List<Feast>>
        >
    with $FutureModifier<List<Feast>>, $StreamProvider<List<Feast>> {
  /// The feasts of the week beginning [weekStart].
  const WeekFeastsProvider._({
    required WeekFeastsFamily super.from,
    required DateTime super.argument,
  }) : super(
         retry: null,
         name: r'weekFeastsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$weekFeastsHash();

  @override
  String toString() {
    return r'weekFeastsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<Feast>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Feast>> create(Ref ref) {
    final argument = this.argument as DateTime;
    return weekFeasts(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WeekFeastsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$weekFeastsHash() => r'815961fa0e0ef0b9725c49ad45532ccb77a82b3a';

/// The feasts of the week beginning [weekStart].

final class WeekFeastsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Feast>>, DateTime> {
  const WeekFeastsFamily._()
    : super(
        retry: null,
        name: r'weekFeastsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The feasts of the week beginning [weekStart].

  WeekFeastsProvider call(DateTime weekStart) =>
      WeekFeastsProvider._(argument: weekStart, from: this);

  @override
  String toString() => r'weekFeastsProvider';
}

/// One feast; null once it is gone.

@ProviderFor(feastById)
const feastByIdProvider = FeastByIdFamily._();

/// One feast; null once it is gone.

final class FeastByIdProvider
    extends $FunctionalProvider<AsyncValue<Feast?>, Feast?, Stream<Feast?>>
    with $FutureModifier<Feast?>, $StreamProvider<Feast?> {
  /// One feast; null once it is gone.
  const FeastByIdProvider._({
    required FeastByIdFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastByIdProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastByIdHash();

  @override
  String toString() {
    return r'feastByIdProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<Feast?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Feast?> create(Ref ref) {
    final argument = this.argument as String;
    return feastById(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FeastByIdProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastByIdHash() => r'76a20c94e34a1b2a95adcce469f2d696412c2697';

/// One feast; null once it is gone.

final class FeastByIdFamily extends $Family
    with $FunctionalFamilyOverride<Stream<Feast?>, String> {
  const FeastByIdFamily._()
    : super(
        retry: null,
        name: r'feastByIdProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One feast; null once it is gone.

  FeastByIdProvider call(String feastId) =>
      FeastByIdProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastByIdProvider';
}

/// A feast's saved plan.

@ProviderFor(feastPlanRecord)
const feastPlanRecordProvider = FeastPlanRecordFamily._();

/// A feast's saved plan.

final class FeastPlanRecordProvider
    extends
        $FunctionalProvider<
          AsyncValue<FeastPlanRecord?>,
          FeastPlanRecord?,
          Stream<FeastPlanRecord?>
        >
    with $FutureModifier<FeastPlanRecord?>, $StreamProvider<FeastPlanRecord?> {
  /// A feast's saved plan.
  const FeastPlanRecordProvider._({
    required FeastPlanRecordFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastPlanRecordProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastPlanRecordHash();

  @override
  String toString() {
    return r'feastPlanRecordProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<FeastPlanRecord?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<FeastPlanRecord?> create(Ref ref) {
    final argument = this.argument as String;
    return feastPlanRecord(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FeastPlanRecordProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastPlanRecordHash() => r'c80b133db20147aa94bd0584b05b4e149e523133';

/// A feast's saved plan.

final class FeastPlanRecordFamily extends $Family
    with $FunctionalFamilyOverride<Stream<FeastPlanRecord?>, String> {
  const FeastPlanRecordFamily._()
    : super(
        retry: null,
        name: r'feastPlanRecordProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// A feast's saved plan.

  FeastPlanRecordProvider call(String feastId) =>
      FeastPlanRecordProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastPlanRecordProvider';
}

/// The status of a feast's newest run as it has synced here: a hint for
/// the row's badge and the feast form's lock, never the truth (the planning
/// screen reads the server). Null for none.

@ProviderFor(feastRunBadge)
const feastRunBadgeProvider = FeastRunBadgeFamily._();

/// The status of a feast's newest run as it has synced here: a hint for
/// the row's badge and the feast form's lock, never the truth (the planning
/// screen reads the server). Null for none.

final class FeastRunBadgeProvider
    extends
        $FunctionalProvider<
          AsyncValue<FeastRunStatus?>,
          FeastRunStatus?,
          Stream<FeastRunStatus?>
        >
    with $FutureModifier<FeastRunStatus?>, $StreamProvider<FeastRunStatus?> {
  /// The status of a feast's newest run as it has synced here: a hint for
  /// the row's badge and the feast form's lock, never the truth (the planning
  /// screen reads the server). Null for none.
  const FeastRunBadgeProvider._({
    required FeastRunBadgeFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastRunBadgeProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastRunBadgeHash();

  @override
  String toString() {
    return r'feastRunBadgeProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<FeastRunStatus?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<FeastRunStatus?> create(Ref ref) {
    final argument = this.argument as String;
    return feastRunBadge(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FeastRunBadgeProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastRunBadgeHash() => r'8d898bf34bc2132799c9ab3052c27eea11c63df5';

/// The status of a feast's newest run as it has synced here: a hint for
/// the row's badge and the feast form's lock, never the truth (the planning
/// screen reads the server). Null for none.

final class FeastRunBadgeFamily extends $Family
    with $FunctionalFamilyOverride<Stream<FeastRunStatus?>, String> {
  const FeastRunBadgeFamily._()
    : super(
        retry: null,
        name: r'feastRunBadgeProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The status of a feast's newest run as it has synced here: a hint for
  /// the row's badge and the feast form's lock, never the truth (the planning
  /// screen reads the server). Null for none.

  FeastRunBadgeProvider call(String feastId) =>
      FeastRunBadgeProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastRunBadgeProvider';
}

/// What the kitchen has done to a feast's current plan: its ticks and its
/// nudges.

@ProviderFor(feastLive)
const feastLiveProvider = FeastLiveFamily._();

/// What the kitchen has done to a feast's current plan: its ticks and its
/// nudges.

final class FeastLiveProvider
    extends
        $FunctionalProvider<AsyncValue<FeastLive>, FeastLive, Stream<FeastLive>>
    with $FutureModifier<FeastLive>, $StreamProvider<FeastLive> {
  /// What the kitchen has done to a feast's current plan: its ticks and its
  /// nudges.
  const FeastLiveProvider._({
    required FeastLiveFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastLiveProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastLiveHash();

  @override
  String toString() {
    return r'feastLiveProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<FeastLive> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<FeastLive> create(Ref ref) {
    final argument = this.argument as String;
    return feastLive(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FeastLiveProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastLiveHash() => r'283dee32a50c7465fbc8e1243753ba1d07539e55';

/// What the kitchen has done to a feast's current plan: its ticks and its
/// nudges.

final class FeastLiveFamily extends $Family
    with $FunctionalFamilyOverride<Stream<FeastLive>, String> {
  const FeastLiveFamily._()
    : super(
        retry: null,
        name: r'feastLiveProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// What the kitchen has done to a feast's current plan: its ticks and its
  /// nudges.

  FeastLiveProvider call(String feastId) =>
      FeastLiveProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastLiveProvider';
}

/// This home's kitchen; null until it is set.

@ProviderFor(homeKitchen)
const homeKitchenProvider = HomeKitchenProvider._();

/// This home's kitchen; null until it is set.

final class HomeKitchenProvider
    extends
        $FunctionalProvider<
          AsyncValue<HomeKitchen?>,
          HomeKitchen?,
          Stream<HomeKitchen?>
        >
    with $FutureModifier<HomeKitchen?>, $StreamProvider<HomeKitchen?> {
  /// This home's kitchen; null until it is set.
  const HomeKitchenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeKitchenProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeKitchenHash();

  @$internal
  @override
  $StreamProviderElement<HomeKitchen?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<HomeKitchen?> create(Ref ref) {
    return homeKitchen(ref);
  }
}

String _$homeKitchenHash() => r'd6023553425d8f36e6c28c19c8d302233521891d';

/// This home's name (`Oak Road`).

@ProviderFor(homeName)
const homeNameProvider = HomeNameProvider._();

/// This home's name (`Oak Road`).

final class HomeNameProvider
    extends $FunctionalProvider<AsyncValue<String?>, String?, Stream<String?>>
    with $FutureModifier<String?>, $StreamProvider<String?> {
  /// This home's name (`Oak Road`).
  const HomeNameProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homeNameProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homeNameHash();

  @$internal
  @override
  $StreamProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<String?> create(Ref ref) {
    return homeName(ref);
  }
}

String _$homeNameHash() => r'730d7d880207ee4b218adc894dd98dbfd3a60161';

/// The line changes of the week beginning [weekStart], by recipe id.

@ProviderFor(feastWeekOverrides)
const feastWeekOverridesProvider = FeastWeekOverridesFamily._();

/// The line changes of the week beginning [weekStart], by recipe id.

final class FeastWeekOverridesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, List<LineOverride>>>,
          Map<String, List<LineOverride>>,
          Stream<Map<String, List<LineOverride>>>
        >
    with
        $FutureModifier<Map<String, List<LineOverride>>>,
        $StreamProvider<Map<String, List<LineOverride>>> {
  /// The line changes of the week beginning [weekStart], by recipe id.
  const FeastWeekOverridesProvider._({
    required FeastWeekOverridesFamily super.from,
    required DateTime super.argument,
  }) : super(
         retry: null,
         name: r'feastWeekOverridesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastWeekOverridesHash();

  @override
  String toString() {
    return r'feastWeekOverridesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<Map<String, List<LineOverride>>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<Map<String, List<LineOverride>>> create(Ref ref) {
    final argument = this.argument as DateTime;
    return feastWeekOverrides(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is FeastWeekOverridesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastWeekOverridesHash() =>
    r'cd6e3a136b09a96d48edc984f63edf729eebcaa9';

/// The line changes of the week beginning [weekStart], by recipe id.

final class FeastWeekOverridesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          Stream<Map<String, List<LineOverride>>>,
          DateTime
        > {
  const FeastWeekOverridesFamily._()
    : super(
        retry: null,
        name: r'feastWeekOverridesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The line changes of the week beginning [weekStart], by recipe id.

  FeastWeekOverridesProvider call(DateTime weekStart) =>
      FeastWeekOverridesProvider._(argument: weekStart, from: this);

  @override
  String toString() => r'feastWeekOverridesProvider';
}

/// A feast's standing from its newest run, its plan record and what it is
/// planned from now; null while any of those is still loading.

@ProviderFor(feastStanding)
const feastStandingProvider = FeastStandingFamily._();

/// A feast's standing from its newest run, its plan record and what it is
/// planned from now; null while any of those is still loading.

final class FeastStandingProvider
    extends $FunctionalProvider<FeastStanding?, FeastStanding?, FeastStanding?>
    with $Provider<FeastStanding?> {
  /// A feast's standing from its newest run, its plan record and what it is
  /// planned from now; null while any of those is still loading.
  const FeastStandingProvider._({
    required FeastStandingFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastStandingProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastStandingHash();

  @override
  String toString() {
    return r'feastStandingProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<FeastStanding?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastStanding? create(Ref ref) {
    final argument = this.argument as String;
    return feastStanding(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastStanding? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastStanding?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is FeastStandingProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastStandingHash() => r'f43812247995955c54380c46859f6cf414974a39';

/// A feast's standing from its newest run, its plan record and what it is
/// planned from now; null while any of those is still loading.

final class FeastStandingFamily extends $Family
    with $FunctionalFamilyOverride<FeastStanding?, String> {
  const FeastStandingFamily._()
    : super(
        retry: null,
        name: r'feastStandingProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// A feast's standing from its newest run, its plan record and what it is
  /// planned from now; null while any of those is still loading.

  FeastStandingProvider call(String feastId) =>
      FeastStandingProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastStandingProvider';
}

/// A feast's recipes as this week cooks them, in the feast's order, and the
/// servings each is made for: what its plan's amounts are read from. Null
/// while any is still loading; a dish whose recipe is gone, or no longer says
/// what it serves, is left out.

@ProviderFor(feastCooked)
const feastCookedProvider = FeastCookedFamily._();

/// A feast's recipes as this week cooks them, in the feast's order, and the
/// servings each is made for: what its plan's amounts are read from. Null
/// while any is still loading; a dish whose recipe is gone, or no longer says
/// what it serves, is left out.

final class FeastCookedProvider
    extends $FunctionalProvider<FeastCooked?, FeastCooked?, FeastCooked?>
    with $Provider<FeastCooked?> {
  /// A feast's recipes as this week cooks them, in the feast's order, and the
  /// servings each is made for: what its plan's amounts are read from. Null
  /// while any is still loading; a dish whose recipe is gone, or no longer says
  /// what it serves, is left out.
  const FeastCookedProvider._({
    required FeastCookedFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'feastCookedProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$feastCookedHash();

  @override
  String toString() {
    return r'feastCookedProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<FeastCooked?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  FeastCooked? create(Ref ref) {
    final argument = this.argument as String;
    return feastCooked(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FeastCooked? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FeastCooked?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is FeastCookedProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$feastCookedHash() => r'5227de3da709bf9fec2d6e886d06a5c8560b072d';

/// A feast's recipes as this week cooks them, in the feast's order, and the
/// servings each is made for: what its plan's amounts are read from. Null
/// while any is still loading; a dish whose recipe is gone, or no longer says
/// what it serves, is left out.

final class FeastCookedFamily extends $Family
    with $FunctionalFamilyOverride<FeastCooked?, String> {
  const FeastCookedFamily._()
    : super(
        retry: null,
        name: r'feastCookedProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// A feast's recipes as this week cooks them, in the feast's order, and the
  /// servings each is made for: what its plan's amounts are read from. Null
  /// while any is still loading; a dish whose recipe is gone, or no longer says
  /// what it serves, is left out.

  FeastCookedProvider call(String feastId) =>
      FeastCookedProvider._(argument: feastId, from: this);

  @override
  String toString() => r'feastCookedProvider';
}
