/// Riverpod reads over the batches made ahead ([MadeBatch]): the Week's day
/// rows and Cook's *Made ahead*.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../planning/presentation/week_view_models.dart';
import '../data/cook_plan_providers.dart';
import '../domain/made_batch.dart';

part 'made_batch_view_models.g.dart';

@riverpod
Stream<List<MadeBatch>> madeBatches(Ref ref) =>
    ref.watch(madeBatchRepositoryProvider).watchMadeBatches();

/// The batches made on [day], the ones since used up included: the day still
/// cooked them.
@riverpod
List<MadeBatch> madeBatchesOn(Ref ref, DateTime day) => [
  for (final b
      in ref.watch(madeBatchesProvider).asData?.value ?? const <MadeBatch>[])
    if (b.madeOn == DateTime(day.year, day.month, day.day)) b,
];

/// What is on the shelf today, soonest out of date first.
@riverpod
List<MadeBatch> batchesOnHand(Ref ref) => onHand(
  ref.watch(madeBatchesProvider).asData?.value ?? const <MadeBatch>[],
  ref.watch(todayProvider),
);
