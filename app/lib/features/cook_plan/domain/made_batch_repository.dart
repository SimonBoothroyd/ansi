/// The contract for batches made ahead ([MadeBatch]). Pure Dart.
library;

import 'made_batch.dart';

abstract interface class MadeBatchRepository {
  /// Every batch the home has made or plans to make, the ones said to be all
  /// gone included: a past week still reads as it was cooked.
  Stream<List<MadeBatch>> watchMadeBatches();

  /// Puts [batches] of a recipe on [madeOn]. Returns the new batch's id.
  Future<String> makeBatch({
    required String recipeId,
    required double batches,
    required DateTime madeOn,
  });

  /// Changes how many batches [id] makes.
  Future<void> setBatchSize(String id, double batches);

  /// Takes [id] off its day, as if it was never made.
  Future<void> removeBatch(String id);

  /// Takes back [removeBatch].
  Future<void> restoreBatch(String id);

  /// Says [id] is all gone.
  Future<void> finishBatch(String id);

  /// Takes back [finishBatch].
  Future<void> unfinishBatch(String id);
}
