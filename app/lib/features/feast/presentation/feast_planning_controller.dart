/// The planning screen's state, and the controller that follows a feast's
/// planning on the server, as every device of the home sees it.
///
/// The server is the only truth for a run. This controller reads it
/// (`feast_planning`) on open, on every ring of the doorbell and every
/// rejoin of its channel, on resume, when the network returns, and every
/// 20 s while a run goes; it never concludes anything from a row missing on
/// this device. A run starts only from a *Plan* tap, carried here as the
/// route's intent; opening the screen any other way only reads. A cook's
/// word (an answer, *Stop planning*, …) is a call of its own, sent once per
/// tap and shown as sending until the server answers. Every failure is a
/// state the screen shows in a sentence, so nothing here throws to a widget.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../data/feast_providers.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live_read.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_run.dart';
import '../domain/home_kitchen.dart';

export '../domain/feast_live_read.dart'
    show FeastStrip, FeastStripNone, FeastStripOffline, FeastStripReconnecting;
export '../domain/feast_run.dart'
    show FeastDishProgress, FeastPlanIntent, FeastQuestion, FeastReplyKind;

part 'feast_planning_controller.g.dart';

const _uuid = Uuid();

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
    this.when = '',
  });

  final String topic;

  /// The stretch of the day the question settled, `12:50–14:00`, or empty.
  final String when;
  final String answer;

  /// `you chose`, `Ada chose`.
  final String who;
}

/// What the screen says about the feast, from this device's rows when they
/// are here and from the server's read when they are not.
@immutable
class FeastPlanningFacts {
  const FeastPlanningFacts({
    required this.name,
    required this.dishes,
    this.eatAt,
    this.cooks,
    this.kitchen,
  });

  final String name;

  /// How many dishes it plans.
  final int dishes;

  /// Minutes since midnight; null when not known here.
  final int? eatAt;

  /// Null when not known here.
  final int? cooks;

  /// Null when not known here.
  final HomeKitchen? kitchen;
}

/// The screen: what the planning is at, the connection strip over it, and
/// a cook's word on its way.
@immutable
class FeastPlanningScreen {
  const FeastPlanningScreen(
    this.state, {
    this.strip = const FeastStripNone(),
    this.send,
  });

  final FeastPlanningState state;
  final FeastStrip strip;

  /// The last word a cook sent from here, while it is with the server or
  /// after it failed; null once the server has it.
  final FeastSend? send;

  /// The amber strip: the screen greys and nothing sends.
  bool get frozen => strip is FeastStripOffline;

  /// Whether a tap may send now: not frozen, and nothing else on its way.
  bool get canSend => !frozen && send?.sending != true;
}

/// A cook's word on its way to the server.
@immutable
class FeastSend {
  const FeastSend({
    required this.kind,
    required this.replyId,
    required this.sending,
    this.label,
  });

  final FeastReplyKind kind;

  /// Made once per tap, so a retry of the same tap is the same reply.
  final String replyId;

  /// True while it is with the server; false once it failed.
  final bool sending;

  /// The option tapped or the words typed, for an answer.
  final String? label;
}

@immutable
sealed class FeastPlanningState {
  const FeastPlanningState();
}

/// The first read has not answered: *Catching up with Ansi…*.
final class FeastPlanningOpening extends FeastPlanningState {
  const FeastPlanningOpening();
}

/// The first read failed: *Can't reach Ansi*, trying again at [nextTryAt].
final class FeastPlanningUnreachable extends FeastPlanningState {
  const FeastPlanningUnreachable({this.nextTryAt});

  final DateTime? nextTryAt;
}

/// A *Plan* tap waits for this device to catch up with the server before it
/// builds what the feast is planned from: *Catching up with your recipes…*.
final class FeastPlanningCatchingUp extends FeastPlanningState {
  const FeastPlanningCatchingUp(this.name);

  final String? name;
}

/// Nothing is going and no plan is kept: *Not planned yet.*
final class FeastPlanningNotPlanned extends FeastPlanningState {
  const FeastPlanningNotPlanned(this.name);

  final String name;
}

final class FeastPlanningGone extends FeastPlanningState {
  const FeastPlanningGone();
}

/// The feast's day has passed everywhere: the screen gives way to the
/// timeline.
final class FeastPlanningPast extends FeastPlanningState {
  const FeastPlanningPast();
}

/// The home's kitchen is wanted first.
final class FeastPlanningKitchen extends FeastPlanningState {
  const FeastPlanningKitchen(this.feast);

  final Feast feast;
}

/// Going through the recipes.
final class FeastPlanningRecipes extends FeastPlanningState {
  const FeastPlanningRecipes(this.facts, this.rows, {this.started});

  final FeastPlanningFacts facts;
  final List<FeastDishRow> rows;

  /// `On Ada’s phone, 11:02`; null until the server has started.
  final String? started;
}

/// Working out the timings: waiting on Claude, or on a cook's answer to
/// [question].
final class FeastPlanningTimings extends FeastPlanningState {
  const FeastPlanningTimings(
    this.facts, {
    required this.since,
    required this.answers,
    this.recipesTook,
    this.question,
    this.started,
    this.answeredFirst,
  });

  final FeastPlanningFacts facts;

  /// When the timings began, on this device's clock as the server's read
  /// sets it: the same on every device.
  final DateTime since;
  final List<FeastAnswerRow> answers;

  /// How long the recipes took, when they were gone through.
  final Duration? recipesTook;

  /// Claude's question, waiting for a cook.
  final FeastQuestion? question;

  /// `On Ada’s phone, 11:02`.
  final String? started;

  /// `Ada answered first: All at 200°. Claude is carrying on.`, or `Claude
  /// has your answer.`
  final String? answeredFirst;
}

/// Planned: kept on the feast.
final class FeastPlanningReady extends FeastPlanningState {
  const FeastPlanningReady(
    this.facts, {
    required this.plan,
    required this.spentUsd,
    this.sorted = 0,
    this.kept = 0,
    this.recipesTook,
    this.timingsTook,
    this.plannedAt,
  });

  final FeastPlanningFacts facts;
  final Map<String, Object?> plan;

  /// When it was planned, as the server has it.
  final DateTime? plannedAt;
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
    this.facts, {
    required this.clashes,
    required this.spentUsd,
    required this.canKeepPlanning,
    this.capped = false,
    this.capUsd = 5,
  });

  final FeastPlanningFacts facts;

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
  const FeastPlanningStopped(this.facts, {required this.spentUsd, this.by});

  final FeastPlanningFacts facts;
  final double spentUsd;

  /// `Ada stopped it at 01:52.`, `You stopped it at 01:52.`; null when not
  /// known.
  final String? by;
}

/// Couldn't plan the feast: [message] says why.
final class FeastPlanningFailed extends FeastPlanningState {
  const FeastPlanningFailed(
    this.facts,
    this.message, {
    required this.error,
    this.canTryAgain = true,
  });

  /// Null when the feast itself could not be read.
  final FeastPlanningFacts? facts;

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

/// What the cook reads when something failed on this device, not on the
/// server.
const feastPhoneFailure = 'Something went wrong on this phone. Try again.';

/// What the cook reads when a *Plan* tap could not reach the server.
const feastStartUnreachable =
    'Couldn’t reach Ansi, so nothing was started. Planning happens on '
    'Ansi’s server. Try again once this phone is back online.';

/// What the cook reads when this device could not catch up to plan.
const feastCannotPlanOffline =
    'Planning needs Ansi’s server, and this phone hasn’t caught up with it. '
    'Try again once it’s back online.';

/// How long a *Plan* tap waits for this device to catch up.
const feastCatchUpWait = Duration(seconds: 30);

/// The planning of one feast, read from the server for as long as a screen
/// shows it. Shared by the planning screen, the feast form and the
/// take-off sheet, so they agree.
@riverpod
class FeastPlanningController extends _$FeastPlanningController {
  @override
  FeastPlanningScreen build(String feastId) {
    ref.onDispose(_close);
    return const FeastPlanningScreen(FeastPlanningOpening());
  }

  FeastPlanner? _planner;
  FeastSyncSignals? _signals;
  FeastLink? _link;
  FeastPlanningRead? _read;

  /// The server's clock less this device's, at the last read.
  Duration _offset = Duration.zero;
  // Cancelled in [_close], with the screen.
  // ignore: cancel_subscriptions
  StreamSubscription<FeastBell>? _bell;
  // Cancelled in [_close], with the screen.
  // ignore: cancel_subscriptions
  StreamSubscription<void>? _online;
  Timer? _nextRead;
  Timer? _nextStrip;
  Future<void>? _reading;
  Completer<void>? _queued;
  bool _closed = false;
  Map<String, String> _names = const {};
  Feast? _localFeast;
  HomeKitchen? _localKitchen;
  FeastPlanningState _body = const FeastPlanningOpening();
  FeastSend? _send;

  /// A *Plan* tap under way, so a read does not draw over it.
  bool _tapping = false;

  /// What a tap ended in (a failure, the kitchen wanted) stays on screen
  /// until the cook acts, or a read shows the run going, the feast gone or
  /// its day past.
  bool _holdTap = false;

  /// Whether a read may draw now.
  bool _readDraws(FeastPlanningRead read) {
    if (_tapping) return false;
    if (!_holdTap) return true;
    final moved = read.gone || read.past || (read.run?.status.going ?? false);
    if (moved) _holdTap = false;
    return moved;
  }

  /// The id the current *Plan* tap starts its run with, kept for its
  /// retries; and what it asked.
  String? _tapRun;
  FeastStartMode? _tapMode;
  String? _tapReplace;

  /// The question this device answered, until the server has moved on.
  String? _answered;

  /// The question this device last showed, to say who answered it.
  String? _shown;

  /// *Ada answered first: …*, for the question this device was showing.
  String? _answeredFirst;

  DateTime _now() => DateTime.now();

  void _close() {
    _closed = true;
    _nextRead?.cancel();
    _nextStrip?.cancel();
    final bell = _bell;
    final online = _online;
    _bell = null;
    _online = null;
    unawaited(bell?.cancel());
    unawaited(online?.cancel());
  }

  /// Opens the screen with [intent]: reads first, and starts a run only for
  /// a *Plan* tap, once the read says nothing is going.
  Future<void> open([FeastPlanIntent intent = FeastPlanIntent.show]) async {
    if (_link == null) {
      _link = FeastLink.opening(_now());
      try {
        _planner = await ref.read(feastPlannerProvider.future);
        _signals = ref.read(feastSyncSignalsProvider);
      } on Object catch (e) {
        _draw(FeastPlanningFailed(null, feastPhoneFailure, error: e));
        return;
      }
      if (_closed) return;
      _listen();
      unawaited(_loadLocal());
    }
    await _readNow();
    if (_closed) return;
    if (intent == FeastPlanIntent.show) return;
    final read = _read;
    if (read == null) return;
    final going = read.run?.status.going ?? false;
    if (going || read.gone || read.past) return;
    if (intent == FeastPlanIntent.plan && (read.plan?.hasPlan ?? false)) {
      return;
    }
    await _tap(
      intent == FeastPlanIntent.plan
          ? FeastStartMode.plan
          : FeastStartMode.planAgain,
    );
  }

  void _listen() {
    final planner = _planner!;
    _bell = planner
        .changes(feastId)
        .listen(
          (bell) {
            final link = _link;
            if (link == null) return;
            switch (bell) {
              case FeastBell.ring:
                unawaited(_readNow());
              case FeastBell.subscribed:
                _link = link.channelIs(FeastChannel.subscribed, _now());
                unawaited(_readNow());
              case FeastBell.lost:
                _link = link.channelIs(FeastChannel.lost, _now());
                _redraw();
            }
          },
          onError: (Object _) {
            final link = _link;
            if (link == null) return;
            _link = link.channelIs(FeastChannel.lost, _now());
            _redraw();
          },
        );
    _online = _signals!.backOnline().listen((_) => unawaited(_readNow()));
  }

  Future<void> _loadLocal() async {
    final planner = _planner;
    if (planner == null) return;
    try {
      _localFeast = await planner.local(feastId);
      _localKitchen = await planner.localKitchen();
      _names = await planner.memberNames();
    } on Object {
      // The words fall back to the server's read.
    }
    if (!_closed && _read != null && _readDraws(_read!)) {
      _apply(_read!);
      _redraw();
    }
  }

  /// The app came back to the front: read at once.
  void resumed() {
    if (_link != null) unawaited(_readNow());
  }

  /// *Try now*.
  Future<void> tryNow() => _readNow();

  /// Reads now; a ring while a read is in flight queues one more behind it,
  /// and every caller meanwhile waits for that one.
  Future<void> _readNow() async {
    if (_closed || _planner == null) return;
    if (_reading != null) return (_queued ??= Completer<void>()).future;
    final read = _readOnce();
    _reading = read;
    try {
      await read;
    } finally {
      _reading = null;
    }
    final queued = _queued;
    _queued = null;
    if (queued == null) return;
    if (!_closed) await _readNow();
    queued.complete();
  }

  Future<void> _readOnce() async {
    final planner = _planner!;
    final last = _read;
    // The plan's body is wanted unless a run is going; a read that says it
    // has a plan but carried none is read again with it.
    final withPlan = !(last?.run?.status.going ?? false);
    final asked = _now();
    try {
      var read = await planner.read(feastId, withPlan: withPlan);
      if (!withPlan && _wantsPlan(read)) {
        read = await planner.read(feastId, withPlan: true);
      }
      if (_closed) return;
      final now = _now();
      _offset = read.now.difference(asked.add(now.difference(asked) ~/ 2));
      _link = _link!.readOk(now);
      _read = read;
      if (_readDraws(read)) _apply(read);
      _redraw();
    } on Object catch (e) {
      if (_closed) return;
      _link = _link!.readFailed(_now());
      if (_read == null && !_tapping) {
        _body = e is FeastRefused
            ? FeastPlanningFailed(null, feastPhoneFailure, error: e)
            : FeastPlanningUnreachable(
                nextTryAt: _link!.nextReadAt(going: false, now: _now()),
              );
      }
      _redraw();
    }
    _schedule();
  }

  static bool _wantsPlan(FeastPlanningRead read) {
    final status = read.run?.status;
    final ended = status == null || !status.going;
    return ended && (read.plan?.hasPlan ?? false) && read.plan?.plan == null;
  }

  void _schedule() {
    _nextRead?.cancel();
    final link = _link;
    if (link == null || _closed) return;
    final going = _read?.run?.status.going ?? false;
    final at = link.nextReadAt(going: going, now: _now());
    if (at == null) return;
    final wait = at.difference(_now());
    _nextRead = Timer(
      wait.isNegative ? Duration.zero : wait,
      () => unawaited(_readNow()),
    );
  }

  /// Publishes the state with the strip as it stands now, and wakes again
  /// when the strip will change on its own.
  void _redraw() {
    if (_closed) return;
    final link = _link;
    final now = _now();
    state = FeastPlanningScreen(
      _body,
      strip: link?.strip(now) ?? const FeastStripNone(),
      send: _send,
    );
    _nextStrip?.cancel();
    final at = link?.stripChangesAt();
    if (at != null && at.isAfter(now)) {
      _nextStrip = Timer(at.difference(now), _redraw);
    }
  }

  void _draw(FeastPlanningState body) {
    _body = body;
    _redraw();
  }

  // --- Words to the server ---------------------------------------------------

  /// The question this device is showing, so an answer from another device
  /// can be told apart.
  void showing(FeastQuestion question) {
    if (_shown != question.toolUseId) _answeredFirst = null;
    _shown = question.toolUseId;
  }

  /// A cook's answer to the question waiting. The first answer is the one
  /// kept; one after it is told who answered first.
  Future<void> answer(String text) async {
    final run = _read?.run;
    final question = run?.question;
    if (run == null ||
        question == null ||
        run.status != FeastRunStatus.asking) {
      return;
    }
    final outcome = await _say(
      run,
      FeastReplyKind.answer,
      toolUseId: question.toolUseId,
      answer: text,
      label: text,
    );
    // The server has an answer to it, this one or another's: the sheet
    // closes.
    if (outcome is FeastReplySent || outcome is FeastReplyAnswered) {
      _answered = question.toolUseId;
    }
    if (_read != null) _apply(_read!);
    _redraw();
  }

  /// *Stop planning*: nothing more is spent; what was spent stays spent.
  Future<void> stop() async {
    final run = _read?.run;
    if (run == null || !run.status.going) return;
    await _say(run, FeastReplyKind.stop);
  }

  /// *Keep planning*: the same conversation with as many turns again.
  Future<void> keepPlanning() async {
    final run = _read?.run;
    if (run == null || run.round >= feastMaxRounds) return;
    await _say(run, FeastReplyKind.keepPlanning, round: run.round);
  }

  /// *Allow another $5*: the feast's cap raised, and Claude carries on.
  Future<void> allowMore() async {
    final run = _read?.run;
    if (run != null) await _say(run, FeastReplyKind.allowMore);
  }

  /// *Use it as it is*: the best go kept, its clashes marked.
  Future<void> useAsItIs() async {
    final run = _read?.run;
    if (run != null) await _say(run, FeastReplyKind.useAsIs);
  }

  /// *Try again* after a failure: the server carries on from where it
  /// stopped; a tap that never reached the server is sent again; and a
  /// failure before anything started starts over.
  Future<void> tryAgain() async {
    final run = _read?.run;
    if (_tapMode != null) return _tap(_tapMode!, replace: _tapReplace);
    if (run != null &&
        run.status == FeastRunStatus.stopped &&
        run.error != null) {
      await _say(run, FeastReplyKind.tryAgain);
      return;
    }
    await startOver();
  }

  /// *Start over*: a new run from the beginning, replacing the one shown;
  /// the recipes already gone through are not paid for again, and the
  /// spend so far is carried.
  Future<void> startOver() async {
    final run = _read?.run;
    await _tap(FeastStartMode.startOver, replace: run?.id);
  }

  /// *Plan the feast* from *Not planned yet*.
  Future<void> plan() => _tap(FeastStartMode.plan);

  /// Saves the home's kitchen from the first-time sheet and carries on with
  /// the tap that asked for it.
  Future<void> kitchenSaved(HomeKitchen kitchen) async {
    final planner = _planner;
    if (planner == null) return;
    try {
      await planner.kitchen(kitchen);
    } on Object catch (e) {
      _draw(FeastPlanningFailed(_facts(), feastPhoneFailure, error: e));
      return;
    }
    _localKitchen = kitchen;
    await _tap(_tapMode ?? FeastStartMode.plan, replace: _tapReplace);
  }

  /// Sends [kind] once; a failed send of the same word is retried with the
  /// same reply id. The server's answer, or null when it was not reached.
  Future<FeastReplyOutcome?> _say(
    FeastRun run,
    FeastReplyKind kind, {
    String? toolUseId,
    String? answer,
    int? round,
    String? label,
  }) async {
    final planner = _planner;
    if (planner == null || !state.canSend) return null;
    final last = _send;
    final replyId = last != null && last.kind == kind && last.label == label
        ? last.replyId
        : _uuid.v4();
    _send = FeastSend(
      kind: kind,
      replyId: replyId,
      sending: true,
      label: label,
    );
    _redraw();
    try {
      final outcome = await planner.reply(
        run.id,
        kind,
        replyId: replyId,
        toolUseId: toolUseId,
        answer: answer,
        round: round,
      );
      if (_closed) return null;
      _send = null;
      switch (outcome) {
        case FeastReplySent():
          break;
        case FeastReplyAnswered(:final by, :final answer):
          _answeredFirst = _firstLine(by, answer);
        case FeastReplyMoved():
          break;
      }
      _redraw();
      unawaited(_readNow());
      return outcome;
    } on Object {
      if (_closed) return null;
      _send = FeastSend(
        kind: kind,
        replyId: replyId,
        sending: false,
        label: label,
      );
      _redraw();
      return null;
    }
  }

  String _firstLine(String? by, String answer) {
    if (_isMe(by)) return 'Claude has your answer: $answer.';
    final name = _name(by) ?? 'Another cook';
    return '$name answered first: $answer. Claude is carrying on.';
  }

  /// A *Plan* tap: waits for this device to catch up, builds what the feast
  /// is planned from, and asks the server, which decides.
  Future<void> _tap(FeastStartMode mode, {String? replace}) async {
    final planner = _planner;
    final signals = _signals;
    if (planner == null || signals == null || _tapping || state.frozen) {
      return;
    }
    _tapping = true;
    _holdTap = false;
    if (_tapMode != mode || _tapReplace != replace) _tapRun = null;
    _tapMode = mode;
    _tapReplace = replace;
    try {
      _draw(FeastPlanningCatchingUp(_read?.feast?.name ?? _localFeast?.name));
      if (!await signals.catchUp(feastCatchUpWait)) {
        _draw(
          FeastPlanningFailed(
            _facts(),
            feastCannotPlanOffline,
            error: const FeastPlanningFailure(
              feastCannotPlanOffline,
              code: 'not_caught_up',
            ),
          ),
        );
        return;
      }
      if (_closed) return;
      final opening = await planner.open(feastId);
      switch (opening) {
        case FeastOpenNotHere():
          // Caught up, and still not here: the server says why.
          _tapMode = null;
          _tapping = false;
          await _readNow();
          return;
        case FeastOpenKitchen(:final feast):
          _localFeast = feast;
          _draw(FeastPlanningKitchen(feast));
          return;
        case FeastOpenInputs(:final inputs):
          _localFeast = inputs.feast;
          _localKitchen = inputs.kitchen;
          final noServings = inputs.withoutServings.firstOrNull;
          if (inputs.missing.isNotEmpty || noServings != null) {
            final message = inputs.missing.isNotEmpty
                ? '${inputs.missing.first} isn’t in the Library any more. '
                      'Take it off the feast, or add it back.'
                : feastNeedsServings(noServings!);
            _tapMode = null;
            _draw(
              FeastPlanningFailed(
                _facts(),
                message,
                error: FeastPlanningFailure(
                  message,
                  code: inputs.missing.isNotEmpty ? 'missing' : 'no_servings',
                ),
                canTryAgain: false,
              ),
            );
            return;
          }
          final runId = _tapRun ??= _uuid.v4();
          final FeastStartOutcome outcome;
          try {
            outcome = await planner.start(
              inputs,
              runId: runId,
              mode: mode,
              replace: replace,
            );
          } on Object catch (e) {
            if (_closed) return;
            _draw(
              FeastPlanningFailed(
                _facts(),
                e is FeastUnreachable
                    ? feastStartUnreachable
                    : feastPhoneFailure,
                error: e,
              ),
            );
            return;
          }
          if (_closed) return;
          // The server has decided: the tap is done.
          _tapRun = null;
          _tapMode = null;
          _tapReplace = null;
          _answered = null;
          _shown = null;
          _answeredFirst = null;
          switch (outcome) {
            case FeastStartPast():
              _draw(const FeastPlanningPast());
            case FeastStartGone():
              _draw(const FeastPlanningGone());
            case FeastStarted() ||
                FeastStartGoing() ||
                FeastStartWaiting() ||
                FeastStartPlanned():
              _tapping = false;
              await _readNow();
          }
      }
    } on Object catch (e) {
      if (!_closed) {
        _draw(FeastPlanningFailed(_facts(), feastPhoneFailure, error: e));
      }
    } finally {
      _tapping = false;
      _holdTap = _body is FeastPlanningFailed || _body is FeastPlanningKitchen;
    }
  }

  // --- What the read says ----------------------------------------------------

  FeastPlanningFacts _facts() {
    final local = _localFeast;
    final read = _read;
    return FeastPlanningFacts(
      name: local?.name ?? read?.feast?.name ?? 'Feast',
      dishes: local?.dishes.length ?? read?.run?.dishes.length ?? 0,
      eatAt: local?.eatAt ?? read?.feast?.eatAt,
      cooks: local?.cooks,
      kitchen: _localKitchen,
    );
  }

  void _apply(FeastPlanningRead read) {
    if (read.gone) {
      _body = const FeastPlanningGone();
      return;
    }
    final run = read.run;
    final plan = read.plan;
    final facts = _facts();
    if (run == null || run.status == FeastRunStatus.replaced) {
      _body = plan != null && plan.hasPlan && plan.plan != null
          ? _ready(facts, plan, null)
          : read.past
          ? const FeastPlanningPast()
          : FeastPlanningNotPlanned(facts.name);
      return;
    }
    final started = _startedLine(run);
    switch (run.status) {
      case FeastRunStatus.queued || FeastRunStatus.recipes:
        _body = FeastPlanningRecipes(facts, [
          for (final d in run.dishes)
            FeastDishRow(d.title, d.progress, took: d.took),
        ], started: started);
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
        _body = FeastPlanningTimings(
          facts,
          since: (run.planningStartedAt ?? run.startedAt ?? run.createdAt)
              .toLocal()
              .subtract(_offset),
          answers: [
            for (final a in run.answers)
              FeastAnswerRow(
                topic: a.topic,
                when: a.when,
                answer: a.answer,
                who: _who(a),
              ),
          ],
          recipesTook: run.recipesTook,
          question: question,
          started: started,
          answeredFirst:
              _answeredFirst ??
              (byOther == null || _isMe(byOther.memberId)
                  ? null
                  : _firstLine(byOther.memberId, byOther.answer)),
        );
      case FeastRunStatus.ready || FeastRunStatus.kept:
        _body = plan != null && plan.hasPlan && plan.plan != null
            ? _ready(facts, plan, run)
            : const FeastPlanningOpening();
      case FeastRunStatus.notQuite || FeastRunStatus.capped:
        _body = FeastPlanningNotQuite(
          facts,
          clashes: run.bestViolations,
          spentUsd: run.spentSoFarUsd,
          canKeepPlanning: run.round < feastMaxRounds,
          capped: run.status == FeastRunStatus.capped,
          capUsd: run.capUsd,
        );
      case FeastRunStatus.stopped:
        final error = run.error;
        _body = error == null
            ? FeastPlanningStopped(
                facts,
                spentUsd: run.spentSoFarUsd,
                by: _stoppedLine(run),
              )
            : FeastPlanningFailed(
                facts,
                error.message,
                error: FeastPlanningFailure(error.message, code: error.code),
              );
      case FeastRunStatus.replaced:
        break;
    }
  }

  FeastPlanningReady _ready(
    FeastPlanningFacts facts,
    FeastReadPlan plan,
    FeastRun? run,
  ) => FeastPlanningReady(
    facts,
    plan: plan.plan!,
    plannedAt: plan.plannedAt,
    spentUsd: plan.spentUsd ?? 0,
    sorted: run?.answers.length ?? 0,
    kept: plan.clashes?.length ?? 0,
    recipesTook: run?.recipesTook,
    timingsTook: switch ((run?.planningStartedAt, run?.finishedAt)) {
      (final from?, final to?) => to.difference(from),
      _ => null,
    },
  );

  bool _isMe(String? memberId) =>
      memberId != null && memberId == _planner?.memberId;

  String? _name(String? memberId) => memberId == null ? null : _names[memberId];

  String _who(FeastRunAnswer a) {
    if (_isMe(a.memberId)) return 'you chose';
    final name = _name(a.memberId);
    return name == null ? 'chosen' : '$name chose';
  }

  static String _clockOf(DateTime at) {
    final local = at.toLocal();
    return formatClock(local.hour * 60 + local.minute);
  }

  /// `On Ada’s phone, 11:02`, `On this phone, 11:02`.
  String? _startedLine(FeastRun run) {
    final at = run.startedAt;
    if (at == null) return null;
    final here =
        run.requestedDevice != null && run.requestedDevice == _planner?.device;
    final name = _name(run.requestedBy);
    final where = here
        ? 'this phone'
        : name == null
        ? 'another phone'
        : '$name’s phone';
    return 'On $where, ${_clockOf(at)}';
  }

  /// `Ada stopped it at 01:52.`
  String? _stoppedLine(FeastRun run) {
    final at = run.finishedAt;
    final by = run.stoppedBy;
    if (at == null) return null;
    final who = _isMe(by) ? 'You' : _name(by) ?? 'A cook';
    return '$who stopped it at ${_clockOf(at)}.';
  }
}
