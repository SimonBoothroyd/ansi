/// The server, played by the smoke: no smoke may call Claude, and the local
/// stack's function needs a key. It takes the place of the app's
/// [FeastRunRepository] (`feastRunRepositoryProvider`): `feast_planning`,
/// `feast_plan_start` and `feast_plan_reply` answer as the database's do,
/// over runs kept in memory that move only when the flow says so, the way
/// the `feast-plan` worker would: the recipes one by one, the timings, a
/// question, the plan. Every move rings the doorbell, as a run's row
/// changing does over Realtime.
///
/// The feast and its plan are read from the phone's own rows, which sync
/// keeps the same as the server's. The plan it keeps is written to the
/// feast's `feast_plan` row on the phone, as sync would bring the server's
/// down, and is built from the run's own inputs the way the server builds
/// its first turn (`feastBegin`), so the passing one is held to the real
/// Dart checker. A cook's replies are applied as the server applies them.
///
/// `unreachable` is the network gone: every call fails as a timeout does,
/// and the doorbell is lost until it comes back.
library;

import 'dart:async';
import 'dart:convert';

import 'package:ansi/features/feast/data/feast_repository_impl.dart'
    show feastPlanRowId;
import 'package:ansi/features/feast/domain/feast_check.dart';
import 'package:ansi/features/feast/domain/feast_inputs.dart';
import 'package:ansi/features/feast/domain/feast_plan.dart';
import 'package:ansi/features/feast/domain/feast_recipe_payload.dart';
import 'package:ansi/features/feast/domain/feast_run.dart';
import 'package:ansi/features/feast/domain/feast_setup.dart';
import 'package:powersync/powersync.dart' show PowerSyncDatabase;
import 'package:uuid/uuid.dart';

import 'feast.dart';

const _uuid = Uuid();

/// A reply as the server got it.
typedef SmokeFeastReply = ({
  String runId,
  FeastReplyKind kind,
  String replyId,
  String? toolUseId,
  String? answer,
  int? round,
});

class SmokeFeastServer implements FeastRunRepository {
  SmokeFeastServer(
    this._db, {
    required this.householdId,
    required this.device,
    required this.holdsMinutes,
  });

  final PowerSyncDatabase _db;
  final String householdId;

  /// Who this phone's asks and replies are from: set once the household's
  /// members are known.
  String memberId = '';
  final String device;

  /// What every breakdown task says its result holds for.
  final int holdsMinutes;

  /// What each step costs, so the spend line has something to say.
  static const stepUsd = 0.04;

  final _runs = <String, FeastRun>{};
  final _requests = <String, FeastRunRequest>{};
  final _changed = StreamController<String>.broadcast();
  final _reach = StreamController<bool>.broadcast();
  final _replied = <String>{};

  /// Every reply, in order; one sent again under its id counts once.
  final replies = <SmokeFeastReply>[];

  /// Every run asked for, oldest first.
  final asked = <String>[];

  /// Every start that reached the server, a retry or one turned away
  /// included.
  final starts = <({String runId, FeastStartMode mode, String? replace})>[];

  /// How many times the phone read a feast's planning.
  int reads = 0;

  bool _unreachable = false;

  /// Whether the run's row has reached this phone: false is a cold start,
  /// the badge and the edit doors with nothing to go on.
  bool get badgeArrived => _badgeArrived;
  set badgeArrived(bool here) {
    _badgeArrived = here;
    for (final run in _runs.values) {
      _changed.add(run.feastId);
    }
  }

  bool _badgeArrived = true;

  /// What has synced about [feastId]'s run.
  FeastRun? _local(String feastId) => _badgeArrived ? latestOf(feastId) : null;

  /// The network, gone or back.
  bool get unreachable => _unreachable;
  set unreachable(bool gone) {
    if (gone == _unreachable) return;
    _unreachable = gone;
    _reach.add(!gone);
  }

  /// The newest run of [feastId] not replaced, or null.
  FeastRun? latestOf(String feastId) {
    for (final id in asked.reversed) {
      final run = _runs[id]!;
      if (run.feastId == feastId && run.status != FeastRunStatus.replaced) {
        return run;
      }
    }
    return null;
  }

  FeastRunRequest requestOf(String runId) => _requests[runId]!;

  void _reachable() {
    if (_unreachable) throw const FeastUnreachable('the smoke is offline');
  }

  @override
  Future<FeastPlanningRead> read(
    String feastId, {
    bool withPlan = false,
  }) async {
    reads++;
    _reachable();
    final feast = await _db.getOptional(
      'SELECT f.name, f.day_of_week, f.eat_at, f.deleted_at, '
      'wp.week_start_date FROM feast f '
      'JOIN week_plan wp ON wp.id = f.week_plan_id WHERE f.id = ?',
      [feastId],
    );
    final plan = await _db.getOptional(
      'SELECT * FROM feast_plan WHERE feast_id = ? AND deleted_at IS NULL',
      [feastId],
    );
    DateTime? at(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final start = feast == null
        ? null
        : DateTime.parse('${feast['week_start_date']}T00:00:00Z');
    final eat = (feast?['eat_at'] as String?)?.split(':');
    return FeastPlanningRead(
      now: DateTime.now().toUtc(),
      feast: feast == null
          ? null
          : FeastReadFeast(
              id: feastId,
              name: feast['name'] as String? ?? '',
              day: start!.add(Duration(days: feast['day_of_week'] as int)),
              eatAt: eat == null
                  ? null
                  : int.parse(eat[0]) * 60 + int.parse(eat[1]),
              deleted: feast['deleted_at'] != null,
            ),
      plan: plan == null || plan['plan'] == null
          ? const FeastReadPlan(hasPlan: false)
          : FeastReadPlan(
              hasPlan: true,
              fingerprint: plan['fingerprint'] as String?,
              spentUsd: (plan['spent_usd'] as num?)?.toDouble(),
              clashes: plan['clashes'] == null
                  ? null
                  : [
                      for (final c
                          in jsonDecode(plan['clashes'] as String) as List)
                        c as Map<String, Object?>,
                    ],
              plannedAt: at(plan['planned_at']),
              plannedBy: plan['planned_by'] as String?,
              plan: withPlan
                  ? jsonDecode(plan['plan'] as String) as Map<String, Object?>
                  : null,
              setup: withPlan && plan['setup'] != null
                  ? jsonDecode(plan['setup'] as String) as Map<String, Object?>
                  : null,
            ),
      run: latestOf(feastId),
    );
  }

  @override
  Future<FeastStartOutcome> start(
    FeastRunRequest request, {
    required String runId,
    required FeastStartMode mode,
    String? replace,
  }) async {
    _reachable();
    starts.add((runId: runId, mode: mode, replace: replace));
    // The same tap again: what the first one made.
    if (_runs.containsKey(runId)) return FeastStarted(runId);
    final going = latestOf(request.feastId);
    if (going != null && going.status.going) return FeastStartGoing(going.id);
    if (mode == FeastStartMode.plan) {
      final kept = await _db.getOptional(
        'SELECT fingerprint FROM feast_plan WHERE feast_id = ? '
        'AND plan IS NOT NULL AND deleted_at IS NULL',
        [request.feastId],
      );
      if (kept?['fingerprint'] == request.fingerprint) {
        return const FeastStartPlanned();
      }
    }
    // Every run of the feast that has ended is replaced by the new one.
    var carried = 0.0;
    for (final id in asked) {
      final old = _runs[id]!;
      if (old.feastId != request.feastId || !replaceable(old.status)) continue;
      if (id == replace) carried = old.spentSoFarUsd;
      _runs[id] = _copy(old, status: FeastRunStatus.replaced);
    }
    _requests[runId] = request;
    asked.add(runId);
    _runs[runId] = FeastRun(
      id: runId,
      feastId: request.feastId,
      fingerprint: request.fingerprint,
      status: FeastRunStatus.queued,
      createdAt: DateTime.now().toUtc(),
      carriedUsd: carried,
      requestedBy: memberId,
      requestedDevice: device,
      dishes: [
        for (final (i, d) in request.dishes.indexed)
          FeastRunDish(
            idx: i,
            title: d.title,
            progress: FeastDishProgress.waiting,
          ),
      ],
    );
    _emit(runId);
    return FeastStarted(runId);
  }

  /// What a new start marks replaced: a run that has ended.
  static bool replaceable(FeastRunStatus s) =>
      s == FeastRunStatus.notQuite ||
      s == FeastRunStatus.capped ||
      s == FeastRunStatus.stopped;

  @override
  Future<FeastReplyOutcome> reply(
    String runId,
    FeastReplyKind kind, {
    required String replyId,
    String? toolUseId,
    String? answer,
    int? round,
  }) async {
    _reachable();
    final run = _runs[runId]!;
    if (_replied.add(replyId)) {
      replies.add((
        runId: runId,
        kind: kind,
        replyId: replyId,
        toolUseId: toolUseId,
        answer: answer,
        round: round,
      ));
    } else if (kind != FeastReplyKind.answer) {
      return const FeastReplySent();
    }
    switch (kind) {
      case FeastReplyKind.answer:
        for (final a in run.answers) {
          if (a.toolUseId == toolUseId) {
            return a.memberId == memberId && a.answer == answer
                ? const FeastReplySent()
                : FeastReplyAnswered(by: a.memberId, answer: a.answer);
          }
        }
        if (run.status != FeastRunStatus.asking ||
            run.question?.toolUseId != toolUseId) {
          return FeastReplyMoved(run.status.name);
        }
        _set(
          runId,
          status: FeastRunStatus.planning,
          question: null,
          answers: [
            ...run.answers,
            FeastRunAnswer(
              toolUseId: toolUseId,
              topic: run.question!.topic,
              answer: answer!,
              memberId: memberId,
            ),
          ],
        );
      case FeastReplyKind.stop:
        if (!run.status.going) return FeastReplyMoved(run.status.name);
        _set(runId, status: FeastRunStatus.stopped, stoppedBy: memberId);
      case FeastReplyKind.keepPlanning:
        if (run.status != FeastRunStatus.notQuite) {
          return FeastReplyMoved(run.status.name);
        }
        _set(runId, status: FeastRunStatus.planning, round: run.round + 1);
      case FeastReplyKind.allowMore:
        if (run.status != FeastRunStatus.capped) {
          return FeastReplyMoved(run.status.name);
        }
        _set(runId, status: FeastRunStatus.planning, capUsd: run.capUsd + 5);
      case FeastReplyKind.tryAgain:
        if (run.status != FeastRunStatus.stopped || run.error == null) {
          return FeastReplyMoved(run.status.name);
        }
        _set(runId, status: FeastRunStatus.planning, error: null);
      case FeastReplyKind.useAsIs:
        if (run.status != FeastRunStatus.notQuite &&
            run.status != FeastRunStatus.capped) {
          return FeastReplyMoved(run.status.name);
        }
        await _keep(runId, passing: false);
        _set(runId, status: FeastRunStatus.kept);
    }
    return const FeastReplySent();
  }

  @override
  Stream<FeastBell> changes(String feastId) => Stream.multi((out) {
    if (!_unreachable) out.add(FeastBell.subscribed);
    final rung = _changed.stream
        .where((f) => f == feastId && !_unreachable)
        .listen((_) => out.add(FeastBell.ring));
    final reach = _reach.stream.listen(
      (up) => out.add(up ? FeastBell.subscribed : FeastBell.lost),
    );
    out.onCancel = () async {
      await rung.cancel();
      await reach.cancel();
    };
  });

  @override
  Stream<FeastRunStatus?> watchBadge(String feastId) =>
      Stream<FeastRunStatus?>.multi((out) {
        out.add(_local(feastId)?.status);
        final sub = _changed.stream
            .where((f) => f == feastId)
            .listen((_) => out.add(_local(feastId)?.status));
        out.onCancel = sub.cancel;
      }).distinct();

  @override
  Stream<FeastPlanningHint?> watchAnyPlanning() => Stream.multi((out) {
    Future<void> send() async {
      for (final id in asked.reversed) {
        final run = _runs[id]!;
        if (!run.status.going || !_badgeArrived) continue;
        final row = await _db.getOptional(
          'SELECT name FROM feast WHERE id = ?',
          [run.feastId],
        );
        out.add(
          FeastPlanningHint(
            feastId: run.feastId,
            name: row?['name'] as String? ?? '',
          ),
        );
        return;
      }
      out.add(null);
    }

    unawaited(send());
    final sub = _changed.stream.listen((_) => unawaited(send()));
    out.onCancel = sub.cancel;
  });

  // ---- The server's steps, as the flow calls them. ----

  /// The run's recipes begin: started, every dish waiting.
  void recipes(String runId) => _set(
    runId,
    status: FeastRunStatus.recipes,
    startedAt: DateTime.now().toUtc(),
  );

  /// Dish [idx] is [progress], having taken [took].
  void dish(
    String runId,
    int idx,
    FeastDishProgress progress, {
    Duration? took,
  }) {
    final run = _runs[runId]!;
    _set(
      runId,
      spent: progress == FeastDishProgress.done ? stepUsd : 0,
      dishes: [
        for (final d in run.dishes)
          if (d.idx == idx)
            FeastRunDish(
              idx: d.idx,
              title: d.title,
              progress: progress,
              took: took,
            )
          else
            d,
      ],
    );
  }

  /// Every dish done, and the timings begin.
  void timings(String runId) {
    final run = _runs[runId]!;
    _set(
      runId,
      status: FeastRunStatus.planning,
      planningStartedAt: DateTime.now().toUtc(),
      dishes: [
        for (final d in run.dishes)
          if (d.progress == FeastDishProgress.doneBefore)
            d
          else
            FeastRunDish(
              idx: d.idx,
              title: d.title,
              progress: FeastDishProgress.done,
              took: d.took ?? const Duration(seconds: 2),
            ),
      ],
    );
  }

  /// Claude asks [question] (`{topic, question, options}`).
  void ask(String runId, String toolUseId, Map<String, Object?> question) {
    _set(
      runId,
      status: FeastRunStatus.asking,
      spent: stepUsd,
      question: FeastQuestion.tryParse({...question, 'tool_use_id': toolUseId}),
    );
  }

  /// A plan that passes the checker, kept on the feast: Ready.
  Future<void> plan(String runId) async {
    await _keep(runId, passing: true);
    _set(
      runId,
      status: FeastRunStatus.ready,
      spent: stepUsd,
      finishedAt: DateTime.now().toUtc(),
    );
  }

  /// The round's turns ran out ([capped]: the money did) with a best go
  /// that clashes.
  void notQuite(String runId, {bool capped = false}) {
    final (:setup, :plan) = _built(runId, passing: false);
    final run = _runs[runId]!;
    _set(
      runId,
      status: capped ? FeastRunStatus.capped : FeastRunStatus.notQuite,
      // The server stops at the cap, passing it by at most one call: the
      // spend reads as it would, a step past the cap.
      spent: capped ? run.capUsd - run.spentSoFarUsd + stepUsd : stepUsd,
      bestViolations: [for (final v in checkFeast(setup, plan)) v.message],
      finishedAt: DateTime.now().toUtc(),
    );
  }

  /// Stopped by a failure, which says [message].
  void fail(String runId, String message, {String? code}) => _set(
    runId,
    status: FeastRunStatus.stopped,
    error: FeastRunError(message, code: code),
    finishedAt: DateTime.now().toUtc(),
  );

  /// Another phone's run of the [request]'s feast, under way: as if [by]
  /// asked on [onDevice].
  Future<String> startElsewhere(
    FeastRunRequest request, {
    required String by,
    required String onDevice,
  }) async {
    final id = _uuid.v4();
    final began = await start(request, runId: id, mode: FeastStartMode.plan);
    if (began is! FeastStarted) throw StateError('not started: $began');
    _runs[id] = _copy(
      _runs[id]!,
      requestedBy: by,
      requestedDevice: onDevice,
      status: FeastRunStatus.recipes,
      startedAt: DateTime.now().toUtc(),
    );
    _emit(id);
    return id;
  }

  // ---- Inside. ----

  ({FeastSetup setup, FeastPlan plan, Map<String, Object?> json}) _build(
    String runId, {
    required bool passing,
  }) {
    final request = _requests[runId]!;
    final inputs = FeastRunInputs.fromJson(request.inputs);
    final payloads = [
      for (final d in request.dishes) FeastRecipePayload.fromJson(d.payload),
    ];
    final begun = feastBegin(inputs, payloads, [
      for (final p in payloads) _breakdown(p),
    ]);
    final turn = jsonDecode(begun.firstTurn) as Map<String, Object?>;
    final json = passing
        ? feastPassingPlan(turn, holdsMinutes: holdsMinutes)
        : feastClashingPlan(turn, holdsMinutes: holdsMinutes);
    return (setup: begun.setup, plan: FeastPlan.fromJson(json), json: json);
  }

  ({FeastSetup setup, FeastPlan plan}) _built(
    String runId, {
    required bool passing,
  }) {
    final b = _build(runId, passing: passing);
    return (setup: b.setup, plan: b.plan);
  }

  /// One task covering all of the recipe's work, as a breakdown reads.
  Map<String, Object?> _breakdown(FeastRecipePayload p) => {
    'dish': p.dish,
    'tasks': [
      {
        'id': '${p.dish}-1',
        'label': 'Make it',
        'kind': 'hands',
        'minutes_low': 5,
        'minutes_high': 10,
        'place': 'none',
        'temp_c': null,
        'after': <String>[],
        'sources': p.requiredSources,
        'holds_minutes': holdsMinutes,
        'prep': false,
        'timer': null,
      },
    ],
  };

  /// Writes the run's plan to its feast's `feast_plan` row, as the server
  /// does and sync brings down. Local tables are views: a SELECT, then an
  /// INSERT or UPDATE.
  Future<void> _keep(String runId, {required bool passing}) async {
    final run = _runs[runId]!;
    final b = _build(runId, passing: passing);
    final clashes = checkFeast(b.setup, b.plan);
    if (passing && clashes.isNotEmpty) {
      throw StateError('the passing plan clashes: $clashes');
    }
    final id = feastPlanRowId(run.feastId);
    final now = DateTime.now().toUtc().toIso8601String();
    final values = [
      jsonEncode(b.json),
      jsonEncode(b.setup.toJson()),
      run.fingerprint,
      if (passing) null else jsonEncode([for (final c in clashes) c.toJson()]),
      run.spentSoFarUsd + stepUsd,
      now,
      run.requestedBy,
    ];
    await _db.writeTransaction((tx) async {
      final there = await tx.getOptional(
        'SELECT id FROM feast_plan WHERE id = ?',
        [id],
      );
      if (there == null) {
        await tx.execute(
          'INSERT INTO feast_plan (id, household_id, feast_id, created_at, '
          'updated_at) VALUES (?, ?, ?, ?, ?)',
          [id, householdId, run.feastId, now, now],
        );
      }
      await tx.execute(
        'UPDATE feast_plan SET plan = ?, setup = ?, fingerprint = ?, '
        'clashes = ?, spent_usd = ?, planned_at = ?, planned_by = ?, '
        'deleted_at = NULL, updated_at = ? WHERE id = ?',
        [...values, now, id],
      );
    });
  }

  void _set(
    String runId, {
    FeastRunStatus? status,
    double spent = 0,
    int? round,
    double? capUsd,
    Object? question = _keepField,
    List<FeastRunAnswer>? answers,
    List<String>? bestViolations,
    Object? error = _keepField,
    String? stoppedBy,
    DateTime? startedAt,
    DateTime? planningStartedAt,
    DateTime? finishedAt,
    List<FeastRunDish>? dishes,
  }) {
    final run = _runs[runId]!;
    _runs[runId] = _copy(
      run,
      status: status,
      spentUsd: run.spentUsd + spent,
      round: round,
      capUsd: capUsd,
      question: question,
      answers: answers,
      bestViolations: bestViolations,
      error: error,
      stoppedBy: stoppedBy,
      startedAt: startedAt,
      planningStartedAt: planningStartedAt,
      finishedAt: finishedAt,
      dishes: dishes,
    );
    _emit(runId);
  }

  static const _keepField = Object();

  static FeastRun _copy(
    FeastRun r, {
    FeastRunStatus? status,
    double? spentUsd,
    int? round,
    double? capUsd,
    Object? question = _keepField,
    List<FeastRunAnswer>? answers,
    List<String>? bestViolations,
    Object? error = _keepField,
    String? requestedBy,
    String? requestedDevice,
    String? stoppedBy,
    DateTime? startedAt,
    DateTime? planningStartedAt,
    DateTime? finishedAt,
    List<FeastRunDish>? dishes,
  }) => FeastRun(
    id: r.id,
    feastId: r.feastId,
    fingerprint: r.fingerprint,
    status: status ?? r.status,
    createdAt: r.createdAt,
    round: round ?? r.round,
    spentUsd: spentUsd ?? r.spentUsd,
    carriedUsd: r.carriedUsd,
    capUsd: capUsd ?? r.capUsd,
    question: identical(question, _keepField)
        ? r.question
        : question as FeastQuestion?,
    answers: answers ?? r.answers,
    bestViolations: bestViolations ?? r.bestViolations,
    error: identical(error, _keepField) ? r.error : error as FeastRunError?,
    requestedBy: requestedBy ?? r.requestedBy,
    requestedDevice: requestedDevice ?? r.requestedDevice,
    stoppedBy: stoppedBy ?? r.stoppedBy,
    startedAt: startedAt ?? r.startedAt,
    askedAt: r.askedAt,
    planningStartedAt: planningStartedAt ?? r.planningStartedAt,
    finishedAt: finishedAt ?? r.finishedAt,
    dishes: dishes ?? r.dishes,
  );

  void _emit(String runId) => _changed.add(_runs[runId]!.feastId);

  Future<void> dispose() async {
    await _changed.close();
    await _reach.close();
  }
}
