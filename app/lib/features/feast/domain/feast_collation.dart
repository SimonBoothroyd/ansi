/// The plan's conversation with the agent, and the loop that runs it. Pure
/// Dart.
///
/// The `feast` function relays one agent turn at a time and runs no tool:
/// the app does. `ask_cook` is the cook's question sheet, `check_plan` is
/// [checkFeast], and `submit_plan` is the checker and then a save. The
/// conversation is append-only (every block goes back as the model wrote
/// it, thinking included) and is saved after every step, so leaving
/// mid-plan and coming back asks nothing twice and pays for no finished
/// turn twice.
library;

import 'dart:convert';

import 'package:meta/meta.dart';

import 'feast_check.dart';
import 'feast_plan.dart';
import 'feast_relay.dart';
import 'feast_setup.dart';
import 'feast_spend.dart';

/// One of the agent's questions: what it is about, the question, and two to
/// four ways to answer. The cook may always answer in their own words.
@immutable
class FeastQuestion {
  const FeastQuestion({
    required this.topic,
    required this.question,
    required this.options,
  });

  /// `oven`, `timing`, `hands` or `other`.
  final String topic;
  final String question;
  final List<({String label, String description})> options;
}

/// A question asked and the cook's answer, for the wait screen's list of
/// what Claude was told.
typedef FeastAnswer = ({String topic, String answer});

/// The best plan the agent has offered so far, and what the checker said of
/// it. *Use it as it is* saves this, its clashes kept.
typedef FeastBestGo = ({
  Map<String, Object?> plan,
  List<FeastViolation> violations,
});

/// The conversation so far, as kept on the phone.
@immutable
class FeastConversation {
  const FeastConversation({
    required this.fingerprint,
    required this.setup,
    required this.messages,
    this.pending = const [],
    this.round = 1,
    this.spentUsd = 0,
    this.answers = const [],
    this.bestPlan,
    this.bestViolations = const [],
  });

  /// A new conversation: the first user turn alone, in round 1. [spentUsd]
  /// carries what earlier attempts at this feast already cost.
  factory FeastConversation.start({
    required String fingerprint,
    required Map<String, Object?> setup,
    required String firstTurn,
    double spentUsd = 0,
  }) => FeastConversation(
    fingerprint: fingerprint,
    setup: setup,
    messages: [
      {'role': 'user', 'content': firstTurn},
    ],
    spentUsd: spentUsd,
  );

  factory FeastConversation.fromJson(Map<String, Object?> json) {
    List<Map<String, Object?>> maps(Object? list) => [
      if (list is List)
        for (final m in list)
          if (m is Map) Map<String, Object?>.from(m),
    ];
    final best = json['best_plan'];
    return FeastConversation(
      fingerprint: json['fingerprint']! as String,
      setup: Map<String, Object?>.from(json['setup']! as Map),
      messages: maps(json['messages']),
      pending: maps(json['pending']),
      round: (json['round'] as num?)?.toInt() ?? 1,
      spentUsd: (json['spent_usd'] as num?)?.toDouble() ?? 0,
      answers: [
        for (final a in maps(json['answers']))
          (topic: '${a['topic']}', answer: '${a['answer']}'),
      ],
      bestPlan: best is Map ? Map<String, Object?>.from(best) : null,
      bestViolations: [
        for (final v in maps(json['best_violations']))
          FeastViolation(
            FeastRule.values.firstWhere(
              (r) => r.name == v['rule'],
              orElse: () => FeastRule.notCovered,
            ),
            '${v['message']}',
            taskIds: [
              if (v['tasks'] case final List<Object?> ids)
                for (final id in ids) '$id',
            ],
          ),
      ],
    );
  }

  /// What the plan is being made from (`feastFingerprint`): a conversation
  /// begun on other inputs is out of date and starts again.
  final String fingerprint;

  /// The setup every check runs against, as sent in the first turn.
  final Map<String, Object?> setup;

  /// The Messages API conversation, oldest first. Odd-length while the app
  /// has the turn; even while the last agent turn's tools are being run.
  final List<Map<String, Object?>> messages;

  /// The `tool_result` blocks for the last agent turn's calls answered so
  /// far. They go back as one user turn once every call has its result.
  final List<Map<String, Object?>> pending;

  /// The round: 1, then one more for each *Keep planning*.
  final int round;

  /// What planning this feast has cost so far, in dollars.
  final double spentUsd;

  /// The cook's answers, in order.
  final List<FeastAnswer> answers;

  final Map<String, Object?>? bestPlan;
  final List<FeastViolation> bestViolations;

  FeastBestGo? get bestGo {
    final plan = bestPlan;
    return plan == null ? null : (plan: plan, violations: bestViolations);
  }

  FeastSetup get setupValue => FeastSetup.fromJson(setup);

  /// The same feast from the beginning: the first turn alone, round 1, the
  /// spend so far kept.
  FeastConversation startedOver() => FeastConversation.start(
    fingerprint: fingerprint,
    setup: setup,
    firstTurn: messages.first['content']! as String,
    spentUsd: spentUsd,
  );

  /// As much room again: the same conversation, the next round.
  FeastConversation keepPlanning() => _copy(round: round + 1);

  FeastConversation _copy({
    List<Map<String, Object?>>? messages,
    List<Map<String, Object?>>? pending,
    int? round,
    double? spentUsd,
    List<FeastAnswer>? answers,
    FeastBestGo? best,
  }) => FeastConversation(
    fingerprint: fingerprint,
    setup: setup,
    messages: messages ?? this.messages,
    pending: pending ?? this.pending,
    round: round ?? this.round,
    spentUsd: spentUsd ?? this.spentUsd,
    answers: answers ?? this.answers,
    bestPlan: best == null ? bestPlan : best.plan,
    bestViolations: best == null ? bestViolations : best.violations,
  );

  Map<String, Object?> toJson() => {
    'fingerprint': fingerprint,
    'setup': setup,
    'messages': messages,
    'pending': pending,
    'round': round,
    'spent_usd': spentUsd,
    'answers': [
      for (final a in answers) {'topic': a.topic, 'answer': a.answer},
    ],
    'best_plan': ?bestPlan,
    'best_violations': [for (final v in bestViolations) v.toJson()],
  };
}

/// Where a run of the loop stopped.
@immutable
sealed class FeastStep {
  const FeastStep(this.conversation);

  final FeastConversation conversation;
}

/// The agent asked the cook something. Answer with [FeastCollation.answer].
final class FeastAsking extends FeastStep {
  const FeastAsking(super.conversation, this.question);

  final FeastQuestion question;
}

/// `submit_plan` passed the checker: [plan] is ready to save.
final class FeastSubmitted extends FeastStep {
  const FeastSubmitted(super.conversation, this.plan);

  final Map<String, Object?> plan;
}

/// The agent used its turns for this round (`turn_cap`): its best go, if it
/// made one, is [FeastConversation.bestGo].
final class FeastAtLimit extends FeastStep {
  const FeastAtLimit(super.conversation);
}

/// A call failed, the model declined, or it stopped without a plan.
/// Nothing is lost: running again carries on from where it stopped.
final class FeastStopped extends FeastStep {
  const FeastStopped(super.conversation, this.error);

  final FeastException error;
}

/// Keeps a conversation on this phone between runs.
abstract interface class FeastConversationStore {
  Future<FeastConversation?> load(String feastId);

  Future<void> save(String feastId, FeastConversation conversation);

  Future<void> clear(String feastId);
}

/// What the cook reads when the agent stops without a plan.
const feastNoPlanMessage = 'Claude stopped before the plan was done.';

/// What the cook reads when the model declines.
const feastRefusedMessage = 'Claude wouldn’t plan this one.';

/// The loop: send the conversation, run the agent's tools, send their
/// results back, until the cook is asked something, a plan passes, the
/// round's turns run out or something fails. Every step is saved.
class FeastCollation {
  const FeastCollation({
    required FeastRelay relay,
    required FeastConversationStore store,
    required String feastId,
  }) : _relay = relay,
       _store = store,
       _feastId = feastId;

  final FeastRelay _relay;
  final FeastConversationStore _store;
  final String _feastId;

  /// Runs [start] on from wherever it stands.
  Future<FeastStep> run(FeastConversation start) async {
    var c = start;
    while (true) {
      final last = c.messages.last;
      if (last['role'] == 'assistant') {
        final calls = _toolUses(last);
        for (final call in calls) {
          final id = '${call['id']}';
          if (c.pending.any((r) => r['tool_use_id'] == id)) continue;
          final input = call['input'];
          switch (call['name']) {
            case 'ask_cook':
              final question = _question(input);
              if (question.error case final error?) {
                c = _withResult(c, id, {'error': error});
                continue;
              }
              await _store.save(_feastId, c);
              return FeastAsking(c, question.value!);
            case final String name
                when name == 'check_plan' || name == 'submit_plan':
              final (result, best) = _check(c, input);
              c = _withResult(c, id, result, best: best);
              if (name == 'submit_plan' && result['ok'] == true) {
                await _store.save(_feastId, c);
                return FeastSubmitted(c, best!.plan);
              }
            default:
              c = _withResult(c, id, {
                'error': 'There is no tool ${call['name']}.',
              });
          }
        }
        c = c._copy(
          messages: [
            ...c.messages,
            {'role': 'user', 'content': c.pending},
          ],
          pending: const [],
        );
        await _store.save(_feastId, c);
        continue;
      }

      final FeastCollateReply reply;
      try {
        reply = await _relay.collate(c.messages, round: c.round);
      } on FeastException catch (e) {
        await _store.save(_feastId, c);
        return e.code == 'turn_cap' ? FeastAtLimit(c) : FeastStopped(c, e);
      }
      c = c._copy(spentUsd: c.spentUsd + feastUsageUsd(reply.usage));
      if (reply.stopReason == 'refusal') {
        await _store.save(_feastId, c);
        return FeastStopped(c, const FeastException(feastRefusedMessage));
      }
      if (_toolUses({'content': reply.content}).isEmpty) {
        // Not kept: the conversation must end on the app's turn, so trying
        // again asks for this turn afresh.
        await _store.save(_feastId, c);
        return FeastStopped(c, const FeastException(feastNoPlanMessage));
      }
      c = c._copy(
        messages: [
          ...c.messages,
          {'role': 'assistant', 'content': reply.content},
        ],
      );
      await _store.save(_feastId, c);
    }
  }

  /// [c] with the cook's [answer] to the question it is waiting on: an
  /// option's label, or the cook's own words.
  FeastConversation answer(FeastConversation c, String answer) {
    final last = c.messages.last;
    for (final call in _toolUses(last)) {
      final id = '${call['id']}';
      if (call['name'] != 'ask_cook') continue;
      if (c.pending.any((r) => r['tool_use_id'] == id)) continue;
      final topic = _question(call['input']).value?.topic ?? 'other';
      return _withResult(c, id, {
        'answer': answer,
      })._copy(answers: [...c.answers, (topic: topic, answer: answer)]);
    }
    throw StateError('no question is waiting for an answer');
  }

  FeastConversation _withResult(
    FeastConversation c,
    String toolUseId,
    Map<String, Object?> result, {
    FeastBestGo? best,
  }) => c._copy(
    pending: [
      ...c.pending,
      {
        'type': 'tool_result',
        'tool_use_id': toolUseId,
        'content': jsonEncode(result),
      },
    ],
    best: best,
  );

  /// `check_plan` and `submit_plan`, as the eval's helper answers them:
  /// `{ok, violations}`, or `{ok: false, error}` naming what could not be
  /// read. A plan that reads is the best go so far.
  (Map<String, Object?>, FeastBestGo?) _check(
    FeastConversation c,
    Object? input,
  ) {
    final plan = input is Map ? input['plan'] : null;
    if (plan == null) {
      return (
        <String, Object?>{'ok': false, 'error': 'input.plan: required'},
        null,
      );
    }
    final FeastPlan parsed;
    try {
      parsed = FeastPlan.fromJson(plan);
    } on FormatException catch (e) {
      return (<String, Object?>{'ok': false, 'error': e.message}, null);
    }
    final violations = checkFeast(c.setupValue, parsed);
    return (
      <String, Object?>{
        'ok': violations.isEmpty,
        'violations': [for (final v in violations) v.toJson()],
      },
      (plan: Map<String, Object?>.from(plan as Map), violations: violations),
    );
  }
}

List<Map<String, Object?>> _toolUses(Map<String, Object?> message) {
  final content = message['content'];
  if (content is! List) return const [];
  return [
    for (final block in content)
      if (block is Map && block['type'] == 'tool_use')
        Map<String, Object?>.from(block),
  ];
}

/// An `ask_cook` input read, or the reason it cannot be asked.
({FeastQuestion? value, String? error}) _question(Object? input) {
  if (input is! Map) return (value: null, error: 'input: expected an object');
  final question = input['question'];
  final options = input['options'];
  if (question is! String || question.trim().isEmpty) {
    return (value: null, error: 'input.question: required');
  }
  if (options is! List || options.length < 2 || options.length > 4) {
    return (value: null, error: 'input.options: give 2 to 4');
  }
  final read = <({String label, String description})>[];
  for (final (i, o) in options.indexed) {
    final label = o is Map ? o['label'] : null;
    final description = o is Map ? o['description'] : null;
    if (label is! String || label.trim().isEmpty) {
      return (value: null, error: 'input.options[$i].label: required');
    }
    read.add((
      label: label.trim(),
      description: description is String ? description.trim() : '',
    ));
  }
  final topic = input['topic'];
  return (
    value: FeastQuestion(
      topic: topic is String ? topic : 'other',
      question: question.trim(),
      options: read,
    ),
    error: null,
  );
}
