// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'made_batch_view_models.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(madeBatches)
const madeBatchesProvider = MadeBatchesProvider._();

final class MadeBatchesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<MadeBatch>>,
          List<MadeBatch>,
          Stream<List<MadeBatch>>
        >
    with $FutureModifier<List<MadeBatch>>, $StreamProvider<List<MadeBatch>> {
  const MadeBatchesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'madeBatchesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$madeBatchesHash();

  @$internal
  @override
  $StreamProviderElement<List<MadeBatch>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<MadeBatch>> create(Ref ref) {
    return madeBatches(ref);
  }
}

String _$madeBatchesHash() => r'b4656976c809a50c8010bc7c706376ea0de049a5';

/// The batches made on [day], the ones since used up included: the day still
/// cooked them.

@ProviderFor(madeBatchesOn)
const madeBatchesOnProvider = MadeBatchesOnFamily._();

/// The batches made on [day], the ones since used up included: the day still
/// cooked them.

final class MadeBatchesOnProvider
    extends
        $FunctionalProvider<List<MadeBatch>, List<MadeBatch>, List<MadeBatch>>
    with $Provider<List<MadeBatch>> {
  /// The batches made on [day], the ones since used up included: the day still
  /// cooked them.
  const MadeBatchesOnProvider._({
    required MadeBatchesOnFamily super.from,
    required DateTime super.argument,
  }) : super(
         retry: null,
         name: r'madeBatchesOnProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$madeBatchesOnHash();

  @override
  String toString() {
    return r'madeBatchesOnProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<List<MadeBatch>> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  List<MadeBatch> create(Ref ref) {
    final argument = this.argument as DateTime;
    return madeBatchesOn(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<MadeBatch> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<MadeBatch>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MadeBatchesOnProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$madeBatchesOnHash() => r'71a50cd9af1842830e2a60e55c87dbb652250a58';

/// The batches made on [day], the ones since used up included: the day still
/// cooked them.

final class MadeBatchesOnFamily extends $Family
    with $FunctionalFamilyOverride<List<MadeBatch>, DateTime> {
  const MadeBatchesOnFamily._()
    : super(
        retry: null,
        name: r'madeBatchesOnProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The batches made on [day], the ones since used up included: the day still
  /// cooked them.

  MadeBatchesOnProvider call(DateTime day) =>
      MadeBatchesOnProvider._(argument: day, from: this);

  @override
  String toString() => r'madeBatchesOnProvider';
}

@ProviderFor(jarCounts)
const jarCountsProvider = JarCountsProvider._();

final class JarCountsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<JarCount>>,
          List<JarCount>,
          Stream<List<JarCount>>
        >
    with $FutureModifier<List<JarCount>>, $StreamProvider<List<JarCount>> {
  const JarCountsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'jarCountsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$jarCountsHash();

  @$internal
  @override
  $StreamProviderElement<List<JarCount>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<JarCount>> create(Ref ref) {
    return jarCounts(ref);
  }
}

String _$jarCountsHash() => r'0f8cc9ca589a35e80c0dd010f926f2936e260806';

/// What is on the shelf today and how much of it, soonest out of date first.

@ProviderFor(jarsOnHand)
const jarsOnHandProvider = JarsOnHandProvider._();

/// What is on the shelf today and how much of it, soonest out of date first.

final class JarsOnHandProvider
    extends $FunctionalProvider<List<JarCount>, List<JarCount>, List<JarCount>>
    with $Provider<List<JarCount>> {
  /// What is on the shelf today and how much of it, soonest out of date first.
  const JarsOnHandProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'jarsOnHandProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$jarsOnHandHash();

  @$internal
  @override
  $ProviderElement<List<JarCount>> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  List<JarCount> create(Ref ref) {
    return jarsOnHand(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<JarCount> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<JarCount>>(value),
    );
  }
}

String _$jarsOnHandHash() => r'd44563ac85fdfb5af6567c293c12e4cde350127d';
