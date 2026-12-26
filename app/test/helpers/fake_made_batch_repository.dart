/// A [MadeBatchRepository] over a list: every write lands and is re-emitted.
library;

import 'dart:async';

import 'package:ansi/features/cook_plan/domain/jar_count.dart';
import 'package:ansi/features/cook_plan/domain/made_batch.dart';
import 'package:ansi/features/cook_plan/domain/made_batch_repository.dart';

class FakeMadeBatchRepository implements MadeBatchRepository {
  FakeMadeBatchRepository([List<MadeBatch> batches = const []])
    : batches = [...batches];

  List<MadeBatch> batches;
  final _removed = <String, MadeBatch>{};
  final _changes = StreamController<void>.broadcast();

  /// What is left in a jar and what is planned from it, by its id: all of it,
  /// and nothing, where unsaid.
  Map<String, JarCount Function(MadeBatch jar)> counts = {};

  /// Every correction said, in batches.
  final said = <(String, double)>[];

  @override
  Stream<List<MadeBatch>> watchMadeBatches() async* {
    yield [...batches];
    yield* _changes.stream.map((_) => [...batches]);
  }

  @override
  Stream<List<JarCount>> watchJarCounts({required DateTime today}) =>
      watchMadeBatches().map(
        (jars) => [
          for (final jar in jars)
            counts[jar.id]?.call(jar) ?? JarCount(jar: jar, box: jar.batches),
        ],
      );

  @override
  Future<void> setLeft(String id, double batches) async {
    said.add((id, batches));
    final was = counts[id];
    counts[id] = (jar) {
      final count = was?.call(jar);
      return JarCount(
        jar: jar,
        box: batches,
        uncounted: count?.uncounted ?? 0,
        coming: count?.coming ?? const [],
      );
    };
    _changes.add(null);
  }

  @override
  Future<String> makeBatch({
    required String recipeId,
    required double batches,
    required DateTime madeOn,
  }) async {
    final id = 'made-${this.batches.length + 1}';
    this.batches = [
      ...this.batches,
      MadeBatch(
        id: id,
        recipeId: recipeId,
        title: recipeId,
        batches: batches,
        madeOn: DateTime(madeOn.year, madeOn.month, madeOn.day),
      ),
    ];
    _changes.add(null);
    return id;
  }

  @override
  Future<void> setBatchSize(String id, double batches) =>
      _edit(id, batches: batches);

  @override
  Future<void> removeBatch(String id) async {
    _removed[id] = batches.firstWhere((b) => b.id == id);
    batches = [
      for (final b in batches)
        if (b.id != id) b,
    ];
    _changes.add(null);
  }

  @override
  Future<void> restoreBatch(String id) async {
    batches = [...batches, _removed.remove(id)!];
    _changes.add(null);
  }

  @override
  Future<void> finishBatch(String id) => _edit(id, goneOn: DateTime(2000));

  @override
  Future<void> unfinishBatch(String id) => _edit(id);

  Future<void> _edit(String id, {double? batches, DateTime? goneOn}) async {
    this.batches = [
      for (final b in this.batches)
        if (b.id != id)
          b
        else
          MadeBatch(
            id: b.id,
            recipeId: b.recipeId,
            title: b.title,
            batches: batches ?? b.batches,
            madeOn: b.madeOn,
            keepsForDays: b.keepsForDays,
            goneOn: goneOn,
            yields: b.yields,
          ),
    ];
    _changes.add(null);
  }
}
