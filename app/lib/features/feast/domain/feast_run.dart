/// A feast planned on the server (`feast-plan`, migration 0069): a run, the
/// dishes it goes through, the question it waits on, and the words a cook
/// sends it. Pure Dart.
///
/// A phone asks by inserting a run and its dishes, and then only reads: the
/// server writes everything else, on every phone of the home at once. A
/// cook's answer, *Stop planning*, *Keep planning* and the rest are replies,
/// inserted once and never read back.
library;

import 'dart:convert';

import 'package:meta/meta.dart';

/// Where a run is. Only the server moves it.
enum FeastRunStatus {
  /// Asked; its dishes are on their way up.
  queued,

  /// Going through the recipes.
  recipes,

  /// Working out the timings.
  planning,

  /// Waiting on a cook's answer.
  asking,

  /// Planned, and kept on the feast.
  ready,

  /// The round's turns ran out before everything fit.
  notQuite,

  /// The best go kept by *Use it as it is*.
  kept,

  /// At what the feast may cost on its own.
  capped,

  /// Stopped: by a cook, or by a failure its error names.
  stopped,

  /// A newer run of the feast took over.
  replaced;

  static FeastRunStatus parse(String? s) => switch (s) {
    'recipes' => recipes,
    'planning' => planning,
    'asking' => asking,
    'ready' => ready,
    'not_quite' => notQuite,
    'kept' => kept,
    'capped' => capped,
    'stopped' => stopped,
    'replaced' => replaced,
    _ => queued,
  };

  /// Still going: the server plans it, or it waits on a cook.
  bool get going =>
      this == queued || this == recipes || this == planning || this == asking;
}

/// One of the agent's questions: what it is about, the question, and two to
/// four ways to answer. The cook may always answer in their own words.
@immutable
class FeastQuestion {
  const FeastQuestion({
    required this.topic,
    required this.question,
    required this.options,
    this.toolUseId = '',
  });

  /// The agent's own id for the question, which an answer names.
  final String toolUseId;

  /// `oven`, `timing`, `hands` or `other`.
  final String topic;
  final String question;
  final List<({String label, String description})> options;

  static FeastQuestion? tryParse(Object? json) {
    if (json is! Map) return null;
    final options = json['options'];
    if (json['question'] is! String || options is! List) return null;
    return FeastQuestion(
      toolUseId: '${json['tool_use_id'] ?? ''}',
      topic: '${json['topic'] ?? 'other'}',
      question: json['question'] as String,
      options: [
        for (final o in options)
          if (o is Map && o['label'] is String)
            (
              label: o['label'] as String,
              description: '${o['description'] ?? ''}',
            ),
      ],
    );
  }
}

/// A question answered, and by whom.
@immutable
class FeastRunAnswer {
  const FeastRunAnswer({
    required this.topic,
    required this.answer,
    this.toolUseId,
    this.memberId,
  });

  final String? toolUseId;
  final String topic;
  final String answer;

  /// Who answered it; null when not known.
  final String? memberId;
}

/// Why a run stopped, in the words the cook reads.
@immutable
class FeastRunError {
  const FeastRunError(this.message, {this.code});

  final String message;

  /// A household-key problem (`no_key`, `key_refused`, `no_credit`, `busy`,
  /// `key_unreadable`), `unreachable`, `refused`, `no_plan`, `breakdown` or
  /// `unreadable`.
  final String? code;

  static FeastRunError? tryParse(Object? json) {
    if (json is! Map || json['message'] is! String) return null;
    return FeastRunError(
      json['message'] as String,
      code: json['code'] as String?,
    );
  }
}

/// Where one dish's recipe is in being gone through.
enum FeastDishProgress { waiting, going, done, doneBefore, failed }

/// One dish of a run.
@immutable
class FeastRunDish {
  const FeastRunDish({
    required this.idx,
    required this.title,
    required this.progress,
    this.took,
  });

  final int idx;
  final String title;
  final FeastDishProgress progress;

  /// How long its breakdown took, once done; null for one done before.
  final Duration? took;

  static FeastDishProgress parseProgress(String? s) => switch (s) {
    'going' => FeastDishProgress.going,
    'done' => FeastDishProgress.done,
    'done_before' => FeastDishProgress.doneBefore,
    'failed' => FeastDishProgress.failed,
    _ => FeastDishProgress.waiting,
  };
}

/// A run as a phone reads it.
@immutable
class FeastRun {
  const FeastRun({
    required this.id,
    required this.feastId,
    required this.fingerprint,
    required this.status,
    required this.createdAt,
    this.round = 1,
    this.spentUsd = 0,
    this.carriedUsd = 0,
    this.capUsd = 5,
    this.question,
    this.answers = const [],
    this.bestViolations,
    this.error,
    this.requestedBy,
    this.requestedDevice,
    this.startedAt,
    this.planningStartedAt,
    this.finishedAt,
    this.dishes = const [],
  });

  /// A run row and its dish rows, as the local database holds them.
  factory FeastRun.fromRows(
    Map<String, Object?> run,
    List<Map<String, Object?>> dishes,
  ) {
    final started = _time(run['started_at']);
    return FeastRun(
      id: run['id']! as String,
      feastId: run['feast_id']! as String,
      fingerprint: '${run['fingerprint'] ?? ''}',
      status: FeastRunStatus.parse(run['status'] as String?),
      createdAt: _time(run['created_at']) ?? DateTime.now(),
      round: (run['round'] as num?)?.toInt() ?? 1,
      spentUsd: (run['spent_usd'] as num?)?.toDouble() ?? 0,
      carriedUsd: (run['carried_usd'] as num?)?.toDouble() ?? 0,
      capUsd: (run['cap_usd'] as num?)?.toDouble() ?? 5,
      question: FeastQuestion.tryParse(_json(run['question'])),
      answers: [
        if (_json(run['answers']) case final List<Object?> list)
          for (final a in list)
            if (a is Map && a['answer'] is String)
              FeastRunAnswer(
                toolUseId: a['tool_use_id'] as String?,
                topic: '${a['topic'] ?? 'other'}',
                answer: a['answer'] as String,
                memberId: a['member_id'] as String?,
              ),
      ],
      bestViolations: switch (_json(run['best_violations'])) {
        final List<Object?> list => [
          for (final v in list)
            if (v is Map && v['message'] is String) v['message'] as String,
        ],
        _ => null,
      },
      error: FeastRunError.tryParse(_json(run['error'])),
      requestedBy: run['requested_by'] as String?,
      requestedDevice: run['requested_device'] as String?,
      startedAt: started,
      planningStartedAt: _time(run['planning_started_at']),
      finishedAt: _time(run['finished_at']),
      dishes: [
        for (final d in dishes)
          FeastRunDish(
            idx: (d['idx'] as num?)?.toInt() ?? 0,
            title: '${d['title'] ?? ''}',
            progress: FeastRunDish.parseProgress(d['status'] as String?),
            took: switch (d['took_ms']) {
              final num ms => Duration(milliseconds: ms.toInt()),
              _ => null,
            },
          ),
      ]..sort((a, b) => a.idx.compareTo(b.idx)),
    );
  }

  final String id;
  final String feastId;
  final String fingerprint;
  final FeastRunStatus status;
  final DateTime createdAt;
  final int round;

  /// What this run has cost.
  final double spentUsd;

  /// What the feast's earlier runs cost since it was last planned.
  final double carriedUsd;

  /// What the feast may cost before Claude stops and asks.
  final double capUsd;
  final FeastQuestion? question;
  final List<FeastRunAnswer> answers;

  /// What the best go still breaks; null when there is no best go.
  final List<String>? bestViolations;
  final FeastRunError? error;
  final String? requestedBy;
  final String? requestedDevice;
  final DateTime? startedAt;
  final DateTime? planningStartedAt;
  final DateTime? finishedAt;
  final List<FeastRunDish> dishes;

  /// *Spent so far*: everything this feast's plan has cost since it was
  /// last planned.
  double get spentSoFarUsd => spentUsd + carriedUsd;

  /// How long the recipes took; null when every one was done before.
  Duration? get recipesTook {
    final from = startedAt;
    final to = planningStartedAt;
    if (from == null || to == null) return null;
    if (dishes.every((d) => d.progress == FeastDishProgress.doneBefore)) {
      return null;
    }
    return to.difference(from);
  }

  static Object? _json(Object? v) {
    if (v is! String) return v;
    try {
      return jsonDecode(v);
    } on FormatException {
      return null;
    }
  }

  static DateTime? _time(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;
}

/// What a cook says to a run.
enum FeastReplyKind {
  answer('answer'),
  keepPlanning('keep_planning'),
  useAsIs('use_as_is'),
  stop('stop'),
  allowMore('allow_more'),
  tryAgain('try_again');

  const FeastReplyKind(this.wire);

  final String wire;
}

/// Asking for a plan: the run's inputs and each dish's recipe as the server
/// plans it from.
@immutable
class FeastRunRequest {
  const FeastRunRequest({
    required this.feastId,
    required this.fingerprint,
    required this.inputs,
    required this.dishes,
  });

  final String feastId;
  final String fingerprint;

  /// `FeastRunInputs.toJson`.
  final Map<String, Object?> inputs;

  /// Each dish: its id in the plan, its title, its recipe and the payload.
  final List<
    ({
      String dish,
      String title,
      String? recipeId,
      Map<String, Object?> payload,
    })
  >
  dishes;
}

/// The runs of this home's feasts.
abstract interface class FeastRunRepository {
  /// The newest run of [feastId] with its dishes, live; null for none.
  Stream<FeastRun?> watchLatest(String feastId);

  /// Asks the server for a plan; returns the run's id.
  Future<String> start(FeastRunRequest request);

  /// Says [kind] to run [runId]. [toolUseId] and [answer] go with an
  /// answer, [round] with *Keep planning*.
  Future<void> reply(
    String runId,
    FeastReplyKind kind, {
    String? toolUseId,
    String? answer,
    int? round,
  });
}
