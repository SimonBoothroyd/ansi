/// The planning screen's state, and the controller that walks a feast
/// through it: the kitchen, the recipes, the timings, Claude's questions,
/// and how it ends.
///
/// Every failure becomes a state the screen shows with its reason, so
/// nothing here throws to a widget. The conversation is kept on the phone
/// after every step ([FeastConversationStore]), so leaving the screen, or
/// the app, loses at most the call in flight.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/feast_providers.dart';
import '../domain/feast.dart';
import '../domain/feast_breakdowns.dart';
import '../domain/feast_collation.dart';
import '../domain/feast_planner.dart';
import '../domain/feast_relay.dart';
import '../domain/home_kitchen.dart';

part 'feast_planning_controller.g.dart';

/// Where one recipe is in being gone through.
enum FeastDishProgress { waiting, going, done, doneBefore, failed }

@immutable
class FeastDishRow {
  const FeastDishRow(this.title, this.progress, {this.took});

  final String title;
  final FeastDishProgress progress;

  /// How long it took, once it is done; null for one done before.
  final Duration? took;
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

/// Being planned on another phone.
final class FeastPlanningElsewhere extends FeastPlanningState {
  const FeastPlanningElsewhere(this.feast, this.who);

  final Feast feast;

  /// The member's name, or null when not known here.
  final String? who;
}

/// Going through the recipes.
final class FeastPlanningRecipes extends FeastPlanningState {
  const FeastPlanningRecipes(this.feast, this.rows);

  final Feast feast;
  final List<FeastDishRow> rows;
}

/// Working out the timings: waiting on Claude, or on the cook's answer to
/// [question].
final class FeastPlanningTimings extends FeastPlanningState {
  const FeastPlanningTimings(
    this.inputs, {
    required this.since,
    required this.answers,
    this.recipesTook,
    this.question,
  });

  final FeastPlanInputs inputs;

  /// When this wait began, for the clock that counts up.
  final DateTime since;
  final List<FeastAnswer> answers;

  /// How long the recipes took, when they were gone through just now.
  final Duration? recipesTook;

  /// Claude's question, waiting for the cook.
  final FeastQuestion? question;
}

/// Planned: saved to the feast.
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

  /// Clashes the cook answered on the way.
  final int sorted;

  /// Clashes kept by *Use it as it is*.
  final int kept;
  final Duration? recipesTook;
  final Duration? timingsTook;
}

/// Claude reached its limit with a best go that still clashes.
final class FeastPlanningNotQuite extends FeastPlanningState {
  const FeastPlanningNotQuite(
    this.inputs, {
    required this.clashes,
    required this.spentUsd,
    required this.canKeepPlanning,
  });

  final FeastPlanInputs inputs;
  final List<String> clashes;
  final double spentUsd;

  /// False at the last round there is.
  final bool canKeepPlanning;
}

/// Nothing came back in time, or Claude reached its limit with no plan.
final class FeastPlanningTooLong extends FeastPlanningState {
  const FeastPlanningTooLong(this.feast, this.body, {required this.error});

  final Feast feast;
  final String body;
  final Object error;
}

/// Couldn't plan the feast: [message] says why.
final class FeastPlanningFailed extends FeastPlanningState {
  const FeastPlanningFailed(this.feast, this.message, {required this.error});

  /// Null when the feast itself could not be read.
  final Feast? feast;
  final String message;
  final Object error;
}

/// `Claude was still going after 6 minutes. …`: the board's words for the
/// app's own wait running out.
const feastTooLongBody =
    'Claude was still going after 6 minutes. Your answers are saved, so '
    'trying again won’t ask them twice.';

/// The same screen when Claude used every round there is with no plan.
const feastNoRoomBody =
    'Claude used all the room it has without making a plan. Your answers '
    'are saved, so trying again won’t ask them twice.';

/// The planning of one feast. Kept alive, so a cook who leaves mid-wait
/// comes back to the same run.
@Riverpod(keepAlive: true)
class FeastPlanningController extends _$FeastPlanningController {
  @override
  FeastPlanningState build(String feastId) => const FeastPlanningOpening();

  FeastPlanner? _planner;
  FeastPlanInputs? _inputs;
  FeastConversation? _c;
  Duration? _recipesTook;
  DateTime? _since;
  bool _busy = false;

  /// Opens planning, or carries on a run in flight. [here] starts over on
  /// this phone when another phone was planning.
  Future<void> begin({bool here = false}) async {
    if (_busy) return;
    final s = state;
    if (!here &&
        (s is FeastPlanningTimings ||
            s is FeastPlanningRecipes ||
            s is FeastPlanningReady ||
            s is FeastPlanningNotQuite)) {
      return;
    }
    await _guard(() => _open(here: here));
  }

  /// Saves the home's kitchen from the first-time sheet and carries on.
  Future<void> kitchenSaved(HomeKitchen kitchen) => _guard(() async {
    final planner = await _plannerNow();
    await planner.kitchen(kitchen);
    await _open();
  });

  /// The cook's answer to the question waiting.
  Future<void> answer(String text) async {
    final c = _c;
    final s = state;
    if (c == null || s is! FeastPlanningTimings || s.question == null) return;
    if (_busy) return;
    await _guard(() async {
      final planner = await _plannerNow();
      final next = await planner.reply(feastId, c, text);
      _c = next;
      await _carryOn(next);
    });
  }

  /// *Keep planning*: the same conversation with as much room again.
  Future<void> keepPlanning() async {
    final c = _c;
    if (c == null || c.round >= feastMaxRounds) return;
    await _guard(() => _carryOn(c.keepPlanning()));
  }

  /// *Start over*: from the first turn, the recipes kept.
  Future<void> startAgain() async {
    final c = _c;
    if (c == null) return _guard(() => _open(here: true));
    await _guard(() => _carryOn(c.startedOver()));
  }

  /// *Use it as it is*: the best go saved, its clashes kept.
  Future<void> useAsItIs() async {
    final c = _c;
    final best = c?.bestGo;
    if (c == null || best == null) return;
    await _guard(() async {
      final planner = await _plannerNow();
      await planner.keep(
        feastId,
        c,
        best.plan,
        clashes: [for (final v in best.violations) v.toJson()],
      );
      _done(c, best.plan, kept: best.violations.length);
    });
  }

  /// *Try again* after a failure: on from where the conversation stands,
  /// or from the start when it never began.
  Future<void> tryAgain() async {
    final c = _c;
    if (c == null) return _guard(_open);
    // A run that used every round there is starts over; any other carries on.
    final atLimit = state is FeastPlanningTooLong && c.round >= feastMaxRounds;
    await _guard(() => _carryOn(atLimit ? c.startedOver() : c));
  }

  Future<FeastPlanner> _plannerNow() async {
    if (_planner case final FeastPlanner planner) return planner;
    final planner = await ref.read(feastPlannerProvider.future);
    _planner = planner;
    return planner;
  }

  /// Runs [step]; any throw becomes *Couldn't plan the feast*.
  Future<void> _guard(Future<void> Function() step) async {
    _busy = true;
    try {
      await step();
    } on Object catch (e) {
      final feast = _inputs?.feast ?? _feastOf(state);
      state = FeastPlanningFailed(feast, _say(e), error: e);
    } finally {
      _busy = false;
    }
  }

  Future<void> _open({bool here = false}) async {
    final planner = await _plannerNow();
    final opening = await planner.open(feastId, here: here);
    switch (opening) {
      case FeastOpenGone():
        state = const FeastPlanningGone();
      case FeastOpenKitchen(:final feast):
        state = FeastPlanningKitchen(feast);
      case FeastOpenElsewhere(:final feast, :final memberName):
        state = FeastPlanningElsewhere(feast, memberName);
      case FeastOpenPlanned(:final inputs, :final record):
        _inputs = inputs;
        state = FeastPlanningReady(
          inputs,
          plan: record.plan!,
          spentUsd: record.spentUsd ?? 0,
          kept: record.clashes?.length ?? 0,
        );
      case FeastOpenResume(:final inputs, :final conversation):
        _inputs = inputs;
        await planner.claim(feastId);
        await _carryOn(conversation);
      case FeastOpenFresh(:final inputs):
        _inputs = inputs;
        await _fresh(planner, inputs);
    }
  }

  Future<void> _fresh(FeastPlanner planner, FeastPlanInputs inputs) async {
    if (inputs.missing.isNotEmpty) {
      await planner.forget(feastId);
      final error = FeastException(
        '${inputs.missing.first} isn’t in the Library any more. '
        'Take it off the feast, or add it back.',
      );
      state = FeastPlanningFailed(inputs.feast, error.message, error: error);
      return;
    }
    await planner.claim(feastId);
    final started = DateTime.now();
    final titles = inputs.titles;
    final rows = [
      for (final t in titles) FeastDishRow(t, FeastDishProgress.waiting),
    ];
    void show() {
      // The first few not yet back are the ones being asked for.
      var going = 0;
      state = FeastPlanningRecipes(inputs.feast, [
        for (final r in rows)
          if (r.progress == FeastDishProgress.waiting &&
              going++ < feastBreakdownParallel)
            FeastDishRow(r.title, FeastDishProgress.going)
          else
            r,
      ]);
    }

    show();
    final results = await planner.goThrough(
      inputs,
      onResult: (i, result) {
        rows[i] = switch (result) {
          FeastBreakdownReady(cached: true) => FeastDishRow(
            titles[i],
            FeastDishProgress.doneBefore,
          ),
          FeastBreakdownReady() => FeastDishRow(
            titles[i],
            FeastDishProgress.done,
            took: DateTime.now().difference(started),
          ),
          FeastBreakdownMissing() => FeastDishRow(
            titles[i],
            FeastDishProgress.failed,
          ),
        };
        show();
      },
    );
    final missing = results.whereType<FeastBreakdownMissing>().firstOrNull;
    if (missing != null) {
      await planner.forget(feastId);
      final error = missing.error ?? FeastException(missing.reason);
      state = FeastPlanningFailed(inputs.feast, _say(error), error: error);
      return;
    }
    _recipesTook = results.every((r) => r is FeastBreakdownReady && r.cached)
        ? null
        : DateTime.now().difference(started);
    final c = await planner.begin(inputs, results.cast<FeastBreakdownReady>());
    await _carryOn(c);
  }

  Future<void> _carryOn(FeastConversation start) async {
    final planner = await _plannerNow();
    final inputs = _inputs!;
    _c = start;
    _since ??= DateTime.now();
    state = FeastPlanningTimings(
      inputs,
      since: _since!,
      answers: start.answers,
      recipesTook: _recipesTook,
    );
    final step = await planner.carryOn(feastId, start);
    final c = step.conversation;
    _c = c;
    switch (step) {
      case FeastAsking(:final question):
        state = FeastPlanningTimings(
          inputs,
          since: _since!,
          answers: c.answers,
          recipesTook: _recipesTook,
          question: question,
        );
      case FeastSubmitted(:final plan):
        await planner.keep(feastId, c, plan);
        _done(c, plan);
      case FeastAtLimit():
        final best = c.bestGo;
        if (best == null) {
          state = FeastPlanningTooLong(
            inputs.feast,
            c.round >= feastMaxRounds ? feastNoRoomBody : feastTooLongBody,
            error: const FeastException(feastNoPlanMessage, code: 'turn_cap'),
          );
        } else {
          state = FeastPlanningNotQuite(
            inputs,
            clashes: [for (final v in best.violations) v.message],
            spentUsd: c.spentUsd,
            canKeepPlanning: c.round < feastMaxRounds,
          );
        }
      case FeastStopped(:final error):
        state = error.code == feastTooLong
            ? FeastPlanningTooLong(inputs.feast, feastTooLongBody, error: error)
            : FeastPlanningFailed(inputs.feast, error.message, error: error);
    }
  }

  void _done(FeastConversation c, Map<String, Object?> plan, {int kept = 0}) {
    final since = _since;
    state = FeastPlanningReady(
      _inputs!,
      plan: plan,
      spentUsd: c.spentUsd,
      sorted: c.answers.length,
      kept: kept,
      recipesTook: _recipesTook,
      timingsTook: since == null ? null : DateTime.now().difference(since),
    );
    _since = null;
  }

  static Feast? _feastOf(FeastPlanningState s) => switch (s) {
    FeastPlanningKitchen(:final feast) => feast,
    FeastPlanningElsewhere(:final feast) => feast,
    FeastPlanningRecipes(:final feast) => feast,
    FeastPlanningTimings(:final inputs) => inputs.feast,
    FeastPlanningReady(:final inputs) => inputs.feast,
    FeastPlanningNotQuite(:final inputs) => inputs.feast,
    FeastPlanningTooLong(:final feast) => feast,
    FeastPlanningFailed(:final feast) => feast,
    FeastPlanningOpening() || FeastPlanningGone() => null,
  };

  static String _say(Object e) => switch (e) {
    FeastException(:final message) => message,
    _ => 'Something went wrong on this phone. Try again.',
  };
}
