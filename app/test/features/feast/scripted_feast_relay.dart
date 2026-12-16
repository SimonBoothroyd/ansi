/// The `feast` function, scripted: each breakdown answers one task covering
/// all of its recipe's work, and each collation call takes the next turn the
/// test queued. Shared by the planning loop's host test and the simulator
/// smoke (`integration_test/feast_test.dart`), so both drive one stand-in.
library;

import 'dart:async';

import 'package:ansi/features/feast/domain/feast_relay.dart';

/// One scripted collation turn: the conversation so far and its round in,
/// the function's reply (or a throw) out.
typedef FeastScriptedTurn =
    FutureOr<FeastCollateReply> Function(
      List<Map<String, Object?>> messages,
      int round,
    );

class ScriptedFeastRelay implements FeastRelay {
  ScriptedFeastRelay({this.holdsMinutes = 30});

  /// What every breakdown task says its result holds for.
  final int holdsMinutes;

  /// The collation turns still to come, taken one per call.
  final turns = <FeastScriptedTurn>[];

  /// Each collation call's round, in order.
  final rounds = <int>[];

  /// Each collation call's messages, copied as they were sent.
  final sent = <List<Map<String, Object?>>>[];

  /// The dish of every breakdown asked for, in order.
  final brokenDown = <String>[];

  /// Awaited before a breakdown answers, with its dish: a test holds a
  /// breakdown open here to see the recipes part-way through.
  Future<void> Function(String dish)? beforeBreakdown;

  int get breakdowns => brokenDown.length;

  static const usage = {'input_tokens': 1000, 'output_tokens': 100};

  @override
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe) async {
    final dish = '${recipe['dish']}';
    brokenDown.add(dish);
    await beforeBreakdown?.call(dish);
    return (
      breakdown: {
        'dish': dish,
        'tasks': [
          {
            'id': '$dish-1',
            'label': 'Make it',
            'kind': 'hands',
            'minutes_low': 5,
            'minutes_high': 10,
            'place': 'none',
            'temp_c': null,
            'after': <String>[],
            'sources': recipe['required_sources'],
            'holds_minutes': holdsMinutes,
            'prep': false,
            'timer': null,
          },
        ],
      },
      stopReason: 'end_turn',
      usage: usage,
    );
  }

  @override
  Future<FeastCollateReply> collate(
    List<Map<String, Object?>> messages, {
    required int round,
  }) async {
    rounds.add(round);
    sent.add([for (final m in messages) Map.of(m)]);
    if (turns.isEmpty) throw StateError('no turn scripted');
    return turns.removeAt(0)(messages, round);
  }
}

/// The model calling tool [name] with [input], as one turn.
FeastCollateReply feastToolCall(
  String name,
  String id,
  Map<String, Object?> input,
) => (
  content: [
    {'type': 'tool_use', 'id': id, 'name': name, 'input': input},
  ],
  stopReason: 'tool_use',
  usage: ScriptedFeastRelay.usage,
);
