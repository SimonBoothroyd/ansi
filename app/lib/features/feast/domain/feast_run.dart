/// A feast planned on the server (`feast-plan`): a run, the dishes it goes
/// through, the question it waits on, and the words a cook sends it. Pure
/// Dart.
///
/// The server is the only truth for a run. A phone starts, reads and
/// answers one by calling it, online (`feast_plan_start`, `feast_planning`,
/// `feast_plan_reply`, migration 0071); the server keeps one going run per
/// feast whatever the phones send. What has synced about a run here is a
/// hint for the Week's badge and the feast form's lock, never a fact about
/// the server: a row missing here means *not here yet*.
library;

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

/// One of the agent's questions: what it is about, the stretch of the day
/// it settles, the question, and two or three ways to answer, each a whole
/// plan for the stretch with a line per dish in it. The cook may always
/// answer in their own words.
@immutable
class FeastQuestion {
  const FeastQuestion({
    required this.topic,
    required this.question,
    required this.options,
    this.toolUseId = '',
    this.when = '',
  });

  /// The agent's own id for the question, which an answer names.
  final String toolUseId;

  /// `oven`, `timing`, `hands` or `other`.
  final String topic;

  /// The stretch of the day it settles, `12:50–14:00`; empty when the agent
  /// gave none.
  final String when;
  final String question;
  final List<({String label, String description, List<String> lines})> options;

  static FeastQuestion? tryParse(Object? json) {
    if (json is! Map) return null;
    final options = json['options'];
    if (json['question'] is! String || options is! List) return null;
    return FeastQuestion(
      toolUseId: '${json['tool_use_id'] ?? ''}',
      topic: '${json['topic'] ?? 'other'}',
      when: json['when'] is String ? (json['when'] as String).trim() : '',
      question: json['question'] as String,
      options: [
        for (final o in options)
          if (o is Map && o['label'] is String)
            (
              label: o['label'] as String,
              description: '${o['description'] ?? ''}',
              lines: [
                if (o['lines'] case final List<Object?> lines)
                  for (final l in lines)
                    if (l is String && l.trim().isNotEmpty) l.trim(),
              ],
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
    this.when = '',
  });

  final String? toolUseId;
  final String topic;

  /// The stretch of the day its question settled, `12:50–14:00`; empty for
  /// an answer from before questions carried one.
  final String when;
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
    this.stoppedBy,
    this.startedAt,
    this.planningStartedAt,
    this.askedAt,
    this.finishedAt,
    this.dishes = const [],
  });

  /// The read's `run` (`feast_planning`) of feast [feastId].
  factory FeastRun.fromJson(String feastId, Map<String, Object?> run) =>
      FeastRun(
        id: '${run['id']}',
        feastId: feastId,
        fingerprint: '${run['fingerprint'] ?? ''}',
        status: FeastRunStatus.parse(run['status'] as String?),
        createdAt: _time(run['created_at']) ?? DateTime.now().toUtc(),
        round: (run['round'] as num?)?.toInt() ?? 1,
        spentUsd: (run['spent_usd'] as num?)?.toDouble() ?? 0,
        carriedUsd: (run['carried_usd'] as num?)?.toDouble() ?? 0,
        capUsd: (run['cap_usd'] as num?)?.toDouble() ?? 5,
        question: FeastQuestion.tryParse(run['question']),
        answers: [
          if (run['answers'] case final List<Object?> list)
            for (final a in list)
              if (a is Map && a['answer'] is String)
                FeastRunAnswer(
                  toolUseId: a['tool_use_id'] as String?,
                  topic: '${a['topic'] ?? 'other'}',
                  when: a['when'] is String ? a['when'] as String : '',
                  answer: a['answer'] as String,
                  memberId: a['member_id'] as String?,
                ),
        ],
        bestViolations: switch (run['best_violations']) {
          final List<Object?> list => [
            for (final v in list)
              if (v is Map && v['message'] is String) v['message'] as String,
          ],
          _ => null,
        },
        error: FeastRunError.tryParse(run['error']),
        requestedBy: run['requested_by'] as String?,
        requestedDevice: run['requested_device'] as String?,
        stoppedBy: run['stopped_by'] as String?,
        startedAt: _time(run['started_at']),
        planningStartedAt: _time(run['planning_started_at']),
        askedAt: _time(run['asked_at']),
        finishedAt: _time(run['finished_at']),
        dishes: [
          if (run['dishes'] case final List<Object?> list)
            for (final d in list)
              if (d is Map)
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

  /// Whether *Use it as it is* has a best go to keep.
  bool get hasBestGo => bestViolations != null;
  final String? requestedBy;
  final String? requestedDevice;

  /// Who sent the *Stop planning* that stopped it; null when not known.
  final String? stoppedBy;
  final DateTime? startedAt;
  final DateTime? planningStartedAt;
  final DateTime? askedAt;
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

/// How a run's screen was opened: only a *Plan* tap starts anything.
enum FeastPlanIntent {
  /// A push, a refresh, a link or the back button: it only reads.
  show,

  /// *Plan the feast*: starts only when nothing is going and no plan is
  /// kept.
  plan,

  /// *Plan again* and the form's *Plan the feast* after an edit: as [plan],
  /// but a plan kept from other inputs does not stop it.
  planAgain,
}

/// What a start asks of the server.
enum FeastStartMode {
  plan('plan'),
  planAgain('plan_again'),

  /// *Start over*: replaces the run the cook was looking at, if it is
  /// still the newest.
  startOver('start_over');

  const FeastStartMode(this.wire);

  final String wire;
}

/// What the server answered a start.
@immutable
sealed class FeastStartOutcome {
  const FeastStartOutcome();

  /// Reads the function's answer; one it does not know throws a
  /// [FormatException].
  static FeastStartOutcome fromJson(Object? json) {
    if (json is! Map) throw FormatException('a start answered $json');
    final run = json['run_id'] as String?;
    return switch (json['outcome']) {
      'started' when run != null => FeastStarted(run),
      'going' when run != null => FeastStartGoing(run),
      'waiting' when run != null => FeastStartWaiting(run),
      'planned' => const FeastStartPlanned(),
      'past' => const FeastStartPast(),
      'gone' => const FeastStartGone(),
      _ => throw FormatException('a start answered $json'),
    };
  }
}

/// A new run was made, by this tap now or before.
final class FeastStarted extends FeastStartOutcome {
  const FeastStarted(this.runId);

  final String runId;
}

/// A run is going; nothing new was made.
final class FeastStartGoing extends FeastStartOutcome {
  const FeastStartGoing(this.runId);

  final String runId;
}

/// The newest run of these inputs waits on a choice.
final class FeastStartWaiting extends FeastStartOutcome {
  const FeastStartWaiting(this.runId);

  final String runId;
}

/// A kept plan this start must not replace.
final class FeastStartPlanned extends FeastStartOutcome {
  const FeastStartPlanned();
}

/// The feast's day has passed everywhere.
final class FeastStartPast extends FeastStartOutcome {
  const FeastStartPast();
}

/// No such feast in this person's homes, or it was taken off the Week.
final class FeastStartGone extends FeastStartOutcome {
  const FeastStartGone();
}

/// What the server answered a cook's word.
@immutable
sealed class FeastReplyOutcome {
  const FeastReplyOutcome();

  static FeastReplyOutcome fromJson(Object? json) {
    if (json is! Map) throw FormatException('a reply answered $json');
    return switch (json['outcome']) {
      'sent' => const FeastReplySent(),
      'answered' => FeastReplyAnswered(
        by: json['by'] as String?,
        answer: '${json['answer'] ?? ''}',
      ),
      'moved' => FeastReplyMoved('${json['status'] ?? ''}'),
      _ => throw FormatException('a reply answered $json'),
    };
  }
}

/// It fitted, and waits for the server's next step.
final class FeastReplySent extends FeastReplyOutcome {
  const FeastReplySent();
}

/// Somebody answered that question first: [by] said [answer].
final class FeastReplyAnswered extends FeastReplyOutcome {
  const FeastReplyAnswered({required this.by, required this.answer});

  final String? by;
  final String answer;
}

/// The run is no longer where the cook saw it ([status]); nothing was sent.
final class FeastReplyMoved extends FeastReplyOutcome {
  const FeastReplyMoved(this.status);

  final String status;
}

/// The feast as the server read it.
@immutable
class FeastReadFeast {
  const FeastReadFeast({
    required this.id,
    required this.name,
    required this.day,
    required this.eatAt,
    this.deleted = false,
  });

  final String id;
  final String name;

  /// The feast's day, a date with no time.
  final DateTime day;

  /// Minutes since midnight; null when it does not read.
  final int? eatAt;
  final bool deleted;
}

/// The plan kept on the feast, as the server read it.
@immutable
class FeastReadPlan {
  const FeastReadPlan({
    required this.hasPlan,
    this.fingerprint,
    this.spentUsd,
    this.clashes,
    this.plannedAt,
    this.plannedBy,
    this.plan,
    this.setup,
  });

  final bool hasPlan;
  final String? fingerprint;
  final double? spentUsd;
  final List<Map<String, Object?>>? clashes;
  final DateTime? plannedAt;
  final String? plannedBy;

  /// The plan and its setup, read only when asked for.
  final Map<String, Object?>? plan;
  final Map<String, Object?>? setup;
}

/// One read of a feast's planning (`feast_planning`): the server's clock,
/// and the feast, its kept plan and its newest run not replaced, each null
/// when there is none.
@immutable
class FeastPlanningRead {
  const FeastPlanningRead({required this.now, this.feast, this.plan, this.run});

  factory FeastPlanningRead.fromJson(String feastId, Object? json) {
    if (json is! Map) throw FormatException('a read answered $json');
    final feast = json['feast'];
    final plan = json['plan'];
    final run = json['run'];
    return FeastPlanningRead(
      now: _readTime(json['now']) ?? DateTime.now().toUtc(),
      feast: feast is Map
          ? FeastReadFeast(
              id: '${feast['id']}',
              name: '${feast['name'] ?? ''}',
              day: _readDay(feast['day']),
              eatAt: _readClock(feast['eat_at']),
              deleted: feast['deleted'] == true,
            )
          : null,
      plan: plan is Map
          ? FeastReadPlan(
              hasPlan: plan['has_plan'] == true,
              fingerprint: plan['fingerprint'] as String?,
              spentUsd: (plan['spent_usd'] as num?)?.toDouble(),
              clashes: switch (plan['clashes']) {
                final List<Object?> list => [
                  for (final c in list)
                    if (c is Map) Map<String, Object?>.from(c),
                ],
                _ => null,
              },
              plannedAt: _readTime(plan['planned_at']),
              plannedBy: plan['planned_by'] as String?,
              plan: switch (plan['plan']) {
                final Map<Object?, Object?> m => Map<String, Object?>.from(m),
                _ => null,
              },
              setup: switch (plan['setup']) {
                final Map<Object?, Object?> m => Map<String, Object?>.from(m),
                _ => null,
              },
            )
          : null,
      run: run is Map
          ? FeastRun.fromJson(feastId, Map<String, Object?>.from(run))
          : null,
    );
  }

  /// The server's clock when it read: every timer counts from it.
  final DateTime now;

  /// Null: not in this person's homes.
  final FeastReadFeast? feast;
  final FeastReadPlan? plan;
  final FeastRun? run;

  /// The only two ways the screen may say a feast is gone.
  bool get gone => feast == null || feast!.deleted;

  /// Whether the feast's day has passed everywhere on Earth: two days after
  /// it, at midnight UTC, as the server reckons it.
  bool get past {
    final day = feast?.day;
    if (day == null) return false;
    return !DateTime.utc(day.year, day.month, day.day + 2).isAfter(now);
  }
}

DateTime? _readTime(Object? v) => v is String ? DateTime.tryParse(v) : null;

DateTime _readDay(Object? v) {
  final d = v is String ? DateTime.tryParse(v) : null;
  return d == null ? DateTime(1970) : DateTime(d.year, d.month, d.day);
}

int? _readClock(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(v.trim());
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// The server could not be reached: no network, or no answer in time.
/// Nothing is concluded from it.
class FeastUnreachable implements Exception {
  const FeastUnreachable([this.cause]);

  final Object? cause;

  @override
  String toString() => 'Ansi could not be reached ($cause)';
}

/// The server refused the call itself: [code] `42501` (not signed in) or
/// `22023` (unreadable).
class FeastRefused implements Exception {
  const FeastRefused(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'feast planning refused ($code): $message';
}

/// What the doorbell says: a change to the feast's run, or the channel's
/// state.
enum FeastBell {
  /// Something changed: read again. The payload is never read.
  ring,

  /// The channel is joined, first or again: read, to catch what a dropped
  /// socket missed.
  subscribed,

  /// The channel is down; the client rejoins by itself.
  lost,
}

/// The runs of this home's feasts, on the server.
abstract interface class FeastRunRepository {
  /// The feast's planning as the server has it, with the kept plan when
  /// [withPlan]. Throws [FeastUnreachable] when it cannot be asked.
  Future<FeastPlanningRead> read(String feastId, {bool withPlan = false});

  /// Asks the server to plan [request], as [mode]; [runId] is made once
  /// per tap, so a retry finds its own run. [replace] is the run *Start
  /// over* was tapped on.
  Future<FeastStartOutcome> start(
    FeastRunRequest request, {
    required String runId,
    required FeastStartMode mode,
    String? replace,
  });

  /// Says [kind] to run [runId]; [replyId] is made once per tap.
  /// [toolUseId] and [answer] go with an answer, [round] with *Keep
  /// planning*.
  Future<FeastReplyOutcome> reply(
    String runId,
    FeastReplyKind kind, {
    required String replyId,
    String? toolUseId,
    String? answer,
    int? round,
  });

  /// The doorbell for [feastId]'s runs, live while listened to.
  Stream<FeastBell> changes(String feastId);

  /// The status of [feastId]'s newest run as it has synced here: a hint for
  /// the Week's badge and the feast form's lock, never the truth. Null for
  /// none.
  Stream<FeastRunStatus?> watchBadge(String feastId);
}
