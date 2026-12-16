/// The planning screen's state, and the controller that follows a feast's
/// planning on the server: the kitchen the first time, then the run, as
/// every phone of the home sees it.
///
/// The server plans (`feast-plan`): this phone asks once, then only reads
/// the run as it syncs, and sends a cook's word (an answer, *Stop planning*,
/// *Keep planning*, …) as a reply. Leaving the screen, locking the phone or
/// closing Ansi loses nothing. Every failure becomes a state the screen
/// shows with its reason, in a sentence, so nothing here throws to a widget.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/feast_providers.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_run.dart';
import '../domain/home_kitchen.dart';

export '../domain/feast_run.dart' show FeastDishProgress, FeastQuestion;

part 'feast_planning_controller.g.dart';

@immutable
class FeastDishRow {
  const FeastDishRow(this.title, this.progress, {this.took});

  final String title;
  final FeastDishProgress progress;

  /// How long it took, once it is done; null for one done before.
  final Duration? took;
}

/// A question answered, as the wait screen lists it.
@immutable
class FeastAnswerRow {
  const FeastAnswerRow({
    required this.topic,
    required this.answer,
    required this.who,
  });

  final String topic;
  final String answer;

  /// `you chose`, `Ada chose`.
  final String who;
}

@immutable
sealed class FeastPlanningState {
  const FeastPlanningState();
}

final class FeastPlanningOpening extends FeastPlanningState {
  const FeastPlanningOpening();
}

final class FeastPlanningGone extends FeastPlanningState {
  const FeastPlanningGone();
}

/// The home's kitchen is wanted first.
final class FeastPlanningKitchen extends FeastPlanningState {
  const FeastPlanningKitchen(this.feast);

  final Feast feast;
}

/// Going through the recipes.
final class FeastPlanningRecipes extends FeastPlanningState {
  const FeastPlanningRecipes(this.feast, this.rows, {this.started});

  final Feast feast;
  final List<FeastDishRow> rows;

  /// `On Ada’s phone, 11:02`; null until the server has started.
  final String? started;
}

/// Working out the timings: waiting on Claude, or on a cook's answer to
/// [question].
final class FeastPlanningTimings extends FeastPlanningState {
  const FeastPlanningTimings(
    this.inputs, {
    required this.since,
    required this.answers,
    this.recipesTook,
    this.question,
    this.started,
    this.answeredBy,
  });

  final FeastPlanInputs inputs;

  /// When the timings began, for the clock that counts up: the same on
  /// every phone.
  final DateTime since;
  final List<FeastAnswerRow> answers;

  /// How long the recipes took, when they were gone through.
  final Duration? recipesTook;

  /// Claude's question, waiting for a cook.
  final FeastQuestion? question;

  /// `On Ada’s phone, 11:02`.
  final String? started;

  /// Who answered the question this phone was showing, when it was someone
  /// else: `Claude has Ada’s answer and is carrying on.`
  final String? answeredBy;
}

/// Planned: kept on the feast.
final class FeastPlanningReady extends FeastPlanningState {
  const FeastPlanningReady(
    this.inputs, {
    required this.plan,
    required this.spentUsd,
    this.sorted = 0,
    this.kept = 0,
    this.recipesTook,
    this.timingsTook,
  });

  final FeastPlanInputs inputs;
  final Map<String, Object?> plan;
  final double spentUsd;

  /// Clashes a cook answered on the way.
  final int sorted;

  /// Clashes kept by *Use it as it is*.
  final int kept;
  final Duration? recipesTook;
  final Duration? timingsTook;
}

/// Claude stopped before everything fit: the round's turns ran out, or the
/// feast reached what it may cost on its own ([capped]).
final class FeastPlanningNotQuite extends FeastPlanningState {
  const FeastPlanningNotQuite(
    this.inputs, {
    required this.clashes,
    required this.spentUsd,
    required this.canKeepPlanning,
    this.capped = false,
    this.capUsd = 5,
  });

  final FeastPlanInputs inputs;

  /// What the best go still breaks; null when there is no best go.
  final List<String>? clashes;

  /// *Spent so far*.
  final double spentUsd;

  /// False at the last round there is.
  final bool canKeepPlanning;
  final bool capped;

  /// What the feast may cost now; *Allow another $5* adds to it.
  final double capUsd;

  bool get hasBestGo => clashes != null;
}

/// Planning was stopped by a cook.
final class FeastPlanningStopped extends FeastPlanningState {
  const FeastPlanningStopped(this.feast);

  final Feast feast;
}

/// Couldn't plan the feast: [message] says why.
final class FeastPlanningFailed extends FeastPlanningState {
  const FeastPlanningFailed(
    this.feast,
    this.message, {
    required this.error,
    this.canTryAgain = true,
  });

  /// Null when the feast itself could not be read.
  final Feast? feast;

  /// The sentence the cook reads: never an exception's name.
  final String message;

  /// What *Copy details* copies.
  final Object error;

  /// False when trying again cannot help until something else changes.
  final bool canTryAgain;
}

/// A run that stopped, or a feast that cannot be planned, as *Copy
/// details* copies it.
class FeastPlanningFailure implements Exception {
  const FeastPlanningFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => code == null ? message : '$message (feast-plan: $code)';
}

/// What *Allow another $5* adds to what the feast may cost: the server's
/// `FEAST_PLAN_MORE_USD`.
const feastMoreUsd = 5.0;

/// What the cook reads when something failed on this phone, not on the
/// server.
const feastPhoneFailure = 'Something went wrong on this phone. Try again.';

/// The planning of one feast. Kept alive, so a cook who leaves comes back to
/// the same screen; the run itself lives on the server.
@Riverpod(keepAlive: true)
class FeastPlanningController extends _$FeastPlanningController {
  @override
  FeastPlanningState build(String feastId) {
    // A rebuild (the screen invalidated for *Plan again*) may keep this
    // instance: it starts from nothing, so the next [begin] opens afresh.
    ref.onDispose(() {
      final runs = _runs;
      _runs = null;
      unawaited(runs?.cancel());
    });
    _planner = null;
    _inputs = null;
    _run = null;
    _names = const {};
    _busy = false;
    _asked = null;
    _answered = null;
    _shown = null;
    return const FeastPlanningOpening();
  }

  FeastPlanner? _planner;
  FeastPlanInputs? _inputs;
  StreamSubscription<FeastRun?>? _runs;
  FeastRun? _run;
  Map<String, String> _names = const {};
  bool _busy = false;

  /// The run this phone asked for and has not yet seen come back.
  String? _asked;

  /// The question this phone answered, until the server has it.
  String? _answered;

  /// The question this phone last showed, to say who answered it.
  String? _shown;

  /// Opens planning: the run under way, the plan kept, or a new run.
  Future<void> begin() async {
    if (_busy || _runs != null) return;
    await _guard(_open);
  }

  /// Saves the home's kitchen from the first-time sheet and carries on.
  Future<void> kitchenSaved(HomeKitchen kitchen) => _guard(() async {
    final planner = await _plannerNow();
    await planner.kitchen(kitchen);
    await _open();
  });

  /// The question this phone is showing, so an answer from another phone
  /// can be told apart.
  void showing(FeastQuestion question) => _shown = question.toolUseId;

  /// A cook's answer to the question waiting. The first answer is the one
  /// kept; one sent after it is put by on the server.
  Future<void> answer(String text) async {
    final run = _run;
    final question = run?.question;
    if (run == null ||
        question == null ||
        run.status != FeastRunStatus.asking) {
      return;
    }
    _answered = question.toolUseId;
    _show();
    await _send(
      FeastReplyKind.answer,
      toolUseId: question.toolUseId,
      answer: text,
    );
  }

  /// *Stop planning*: nothing more is spent; what was spent stays spent.
  Future<void> stop() => _send(FeastReplyKind.stop);

  /// *Keep planning*: the same conversation with as many turns again.
  Future<void> keepPlanning() async {
    final run = _run;
    if (run == null || run.round >= feastMaxRounds) return;
    await _send(FeastReplyKind.keepPlanning, round: run.round);
  }

  /// *Allow another $5*: the feast's cap raised, and Claude carries on.
  Future<void> allowMore() => _send(FeastReplyKind.allowMore);

  /// *Use it as it is*: the best go kept, its clashes marked.
  Future<void> useAsItIs() => _send(FeastReplyKind.useAsIs);

  /// *Try again* after a failure: the server carries on from where it
  /// stopped, or a new run when there is nothing to carry on.
  Future<void> tryAgain() async {
    final run = _run;
    if (run != null &&
        run.status == FeastRunStatus.stopped &&
        run.error != null &&
        run.fingerprint == _inputs?.fingerprint) {
      return _send(FeastReplyKind.tryAgain);
    }
    await startOver();
  }

  /// *Start over*: a new run from the beginning; the recipes already gone
  /// through are not paid for again, and the spend so far is carried.
  Future<void> startOver() => _guard(() async {
    final inputs = _inputs;
    if (inputs == null || _runs == null) return _open();
    await _start(inputs);
  });

  Future<FeastPlanner> _plannerNow() async {
    if (_planner case final FeastPlanner planner) return planner;
    final planner = await ref.read(feastPlannerProvider.future);
    _planner = planner;
    return planner;
  }

  /// Runs [step]; any throw becomes *Couldn't plan the feast*, in a
  /// sentence.
  Future<void> _guard(Future<void> Function() step) async {
    _busy = true;
    try {
      await step();
    } on Object catch (e) {
      state = FeastPlanningFailed(
        _inputs?.feast ?? _feastOf(state),
        feastPhoneFailure,
        error: e,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> _send(
    FeastReplyKind kind, {
    String? toolUseId,
    String? answer,
    int? round,
  }) async {
    final run = _run;
    if (run == null) return;
    await _guard(
      () async => (await _plannerNow()).reply(
        run.id,
        kind,
        toolUseId: toolUseId,
        answer: answer,
        round: round,
      ),
    );
  }

  Future<void> _open() async {
    final planner = await _plannerNow();
    final opening = await planner.open(feastId);
    switch (opening) {
      case FeastOpenGone():
        state = const FeastPlanningGone();
      case FeastOpenKitchen(:final feast):
        state = FeastPlanningKitchen(feast);
      case FeastOpenInputs(:final inputs, :final record):
        _inputs = inputs;
        _names = await planner.memberNames();
        final run = await planner.watchRun(feastId).first;
        await _runs?.cancel();
        _runs = null;
        if (_wantsNewRun(run, inputs, record)) {
          await _start(inputs);
          if (state is FeastPlanningFailed) return;
        }
        _runs = planner.watchRun(feastId).listen(
          (run) {
            _run = run;
            if (run != null && run.id == _asked) _asked = null;
            unawaited(_follow());
          },
          onError: (Object e) => state = FeastPlanningFailed(
            inputs.feast,
            feastPhoneFailure,
            error: e,
          ),
        );
    }
  }

  /// Whether [record] is a plan made from what the feast is now.
  static bool _current(FeastPlanRecord? record, FeastPlanInputs inputs) =>
      record != null &&
      record.hasPlan &&
      record.fingerprint == inputs.fingerprint;

  /// No run is under way or waiting on a cook for what the feast is now,
  /// and no plan is kept for it: opening the screen asks for one.
  static bool _wantsNewRun(
    FeastRun? run,
    FeastPlanInputs inputs,
    FeastPlanRecord? record,
  ) {
    if (run != null && run.status.going) return false;
    if (_current(record, inputs)) return false;
    final waiting =
        run != null &&
        run.fingerprint == inputs.fingerprint &&
        (run.status == FeastRunStatus.notQuite ||
            run.status == FeastRunStatus.capped ||
            (run.status == FeastRunStatus.stopped && run.error != null));
    return !waiting;
  }

  Future<void> _start(FeastPlanInputs inputs) async {
    if (inputs.missing.isNotEmpty) {
      final message =
          '${inputs.missing.first} isn’t in the Library any more. '
          'Take it off the feast, or add it back.';
      state = FeastPlanningFailed(
        inputs.feast,
        message,
        error: FeastPlanningFailure(message, code: 'missing'),
        canTryAgain: false,
      );
      return;
    }
    final planner = await _plannerNow();
    _answered = null;
    _shown = null;
    _asked = await planner.start(inputs);
    state = FeastPlanningRecipes(inputs.feast, [
      for (final t in inputs.titles) FeastDishRow(t, FeastDishProgress.waiting),
    ]);
  }

  /// The run as it stands, shown; a kept plan read from the feast.
  Future<void> _follow() async {
    final run = _run;
    final inputs = _inputs;
    if (inputs == null) return;
    if (_asked == null && (run == null || !run.status.going)) {
      final record = await (await _plannerNow()).plan(feastId);
      if (!identical(run, _run)) return;
      // The plan kept for what the feast is now, whichever run (or older
      // build) made it.
      if (_current(record, inputs) &&
          (run == null ||
              run.fingerprint != inputs.fingerprint ||
              run.status == FeastRunStatus.ready ||
              run.status == FeastRunStatus.kept ||
              run.status == FeastRunStatus.replaced ||
              (run.status == FeastRunStatus.stopped && run.error == null))) {
        _ready(inputs, record!, run);
        return;
      }
    }
    _show();
  }

  void _ready(FeastPlanInputs inputs, FeastPlanRecord record, FeastRun? run) {
    final mine = run != null && run.fingerprint == inputs.fingerprint
        ? run
        : null;
    state = FeastPlanningReady(
      inputs,
      plan: record.plan!,
      spentUsd: record.spentUsd ?? 0,
      sorted: mine?.answers.length ?? 0,
      kept: record.clashes?.length ?? 0,
      recipesTook: mine?.recipesTook,
      timingsTook: switch ((mine?.planningStartedAt, mine?.finishedAt)) {
        (final from?, final to?) => to.difference(from),
        _ => null,
      },
    );
  }

  void _show() {
    final inputs = _inputs;
    if (inputs == null) return;
    final run = _run;
    final waiting = [
      for (final t in inputs.titles) FeastDishRow(t, FeastDishProgress.waiting),
    ];
    // The run this phone just asked for shows as asked until it syncs back.
    if (run == null || (_asked != null && run.id != _asked)) {
      if (state is! FeastPlanningRecipes) {
        state = FeastPlanningRecipes(inputs.feast, waiting);
      }
      return;
    }
    final started = _startedLine(run);
    switch (run.status) {
      case FeastRunStatus.queued || FeastRunStatus.recipes:
        state = FeastPlanningRecipes(
          inputs.feast,
          run.dishes.isEmpty
              ? waiting
              : [
                  for (final d in run.dishes)
                    FeastDishRow(d.title, d.progress, took: d.took),
                ],
          started: started,
        );
      case FeastRunStatus.planning || FeastRunStatus.asking:
        final question =
            run.status == FeastRunStatus.asking &&
                run.question?.toolUseId != _answered
            ? run.question
            : null;
        final shown = _shown;
        final byOther = shown == null || question != null
            ? null
            : run.answers.where((a) => a.toolUseId == shown).firstOrNull;
        state = FeastPlanningTimings(
          inputs,
          since: run.planningStartedAt ?? run.startedAt ?? run.createdAt,
          answers: [
            for (final a in run.answers)
              FeastAnswerRow(topic: a.topic, answer: a.answer, who: _who(a)),
          ],
          recipesTook: run.recipesTook,
          question: question,
          started: started,
          answeredBy: byOther == null || _isMe(byOther.memberId)
              ? null
              : _name(byOther.memberId) ?? 'another cook',
        );
      case FeastRunStatus.ready || FeastRunStatus.kept:
        // Planned, but the plan has not synced yet: it shows when it does.
        break;
      case FeastRunStatus.notQuite || FeastRunStatus.capped:
        state = FeastPlanningNotQuite(
          inputs,
          clashes: run.bestViolations,
          spentUsd: run.spentSoFarUsd,
          canKeepPlanning: run.round < feastMaxRounds,
          capped: run.status == FeastRunStatus.capped,
          capUsd: run.capUsd,
        );
      case FeastRunStatus.stopped:
        final error = run.error;
        state = error == null
            ? FeastPlanningStopped(inputs.feast)
            : FeastPlanningFailed(
                inputs.feast,
                error.message,
                error: FeastPlanningFailure(error.message, code: error.code),
              );
      case FeastRunStatus.replaced:
        // A newer run took over; it is the one shown once it syncs.
        break;
    }
  }

  bool _isMe(String? memberId) =>
      memberId != null && memberId == _planner?.memberId;

  String? _name(String? memberId) => memberId == null ? null : _names[memberId];

  String _who(FeastRunAnswer a) {
    if (_isMe(a.memberId)) return 'you chose';
    final name = _name(a.memberId);
    return name == null ? 'chosen' : '$name chose';
  }

  /// `On Ada’s phone, 11:02`, `On this phone, 11:02`.
  String? _startedLine(FeastRun run) {
    final at = run.startedAt;
    if (at == null) return null;
    final local = at.toLocal();
    final clock = formatClock(local.hour * 60 + local.minute);
    final here =
        run.requestedDevice != null && run.requestedDevice == _planner?.device;
    final name = _name(run.requestedBy);
    final where = here
        ? 'this phone'
        : name == null
        ? 'another phone'
        : '$name’s phone';
    return 'On $where, $clock';
  }

  static Feast? _feastOf(FeastPlanningState s) => switch (s) {
    FeastPlanningKitchen(:final feast) => feast,
    FeastPlanningRecipes(:final feast) => feast,
    FeastPlanningTimings(:final inputs) => inputs.feast,
    FeastPlanningReady(:final inputs) => inputs.feast,
    FeastPlanningNotQuite(:final inputs) => inputs.feast,
    FeastPlanningStopped(:final feast) => feast,
    FeastPlanningFailed(:final feast) => feast,
    FeastPlanningOpening() || FeastPlanningGone() => null,
  };
}
