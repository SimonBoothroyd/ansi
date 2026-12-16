/// [FeastRelay] over the `feast` edge function.
///
/// The function answers with server-sent events: a `heartbeat` at once and
/// every 10 s while the model works (Opus thinks in silence, for minutes),
/// then one `result` or `error`, always last. The app gives up after
/// [feastSilenceTimeout] with nothing at all, several missed heartbeats, or
/// [feastTotalTimeout] in all, which is past the function's own longest
/// budget so the function gives up first and says why. Both mirror
/// `FEAST_APP_SILENCE_MS` and `FEAST_APP_TOTAL_MS` in
/// `supabase/functions/feast/index.ts`, whose order against the platform is
/// asserted in `_shared/timeouts.test.ts`; a test here reads the two numbers
/// back.
///
/// Failures map as Ask's do: a household-key problem says so in the key's
/// own words, the function's own sentence wins over a status, and each
/// [FeastException] carries the function's `code` (a key problem, or
/// `turn_cap`) for the caller to act on.
library;

import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../account/domain/claude_key_repository.dart';
import '../../import/data/sse.dart';
import '../domain/feast_relay.dart';

/// The longest the stream may stay silent before the app gives up.
const feastSilenceTimeout = Duration(seconds: 45);

/// The app's whole wait for one feast call.
const feastTotalTimeout = Duration(seconds: 360);

const _unreadable = 'The feast planner sent something this app could not read';

/// Reads the function's event stream and returns the `result` event's data.
/// Takes a plain byte stream so it can be tested without a socket. [silence]
/// is a deadline on the gap between events, restarted by each one.
Future<Map<String, Object?>> readFeastStream(
  Stream<List<int>> bytes, {
  Duration silence = feastSilenceTimeout,
}) {
  final result = Completer<Map<String, Object?>>();
  late final StreamSubscription<SseEvent> events;
  Timer? idle;

  void settle(void Function() complete) {
    if (result.isCompleted) return;
    idle?.cancel();
    complete();
    unawaited(events.cancel());
  }

  void waitAgain() {
    idle?.cancel();
    idle = Timer(
      silence,
      () => settle(
        () => result.completeError(
          FeastException(
            'The feast planner stopped answering (nothing for '
            '${silence.inSeconds} seconds). Try again',
            code: feastTooLong,
          ),
        ),
      ),
    );
  }

  events = decodeSse(bytes).listen(
    (event) {
      // Every frame restarts the clock, known or not, so the function can
      // add an event without a client shipping first.
      waitAgain();
      try {
        switch (event.event) {
          case 'result':
            final data = _objectFrom(event.data);
            settle(() => result.complete(data));
          case 'error':
            throw feastFailure(_objectFrom(event.data));
        }
      } on FeastException catch (e) {
        settle(() => result.completeError(e));
      }
    },
    onError: (Object e, StackTrace stack) => settle(
      () => result.completeError(
        e is FeastException
            ? e
            : const FeastException(
                'The connection to the feast planner dropped. Try again',
              ),
        stack,
      ),
    ),
    onDone: () => settle(
      () => result.completeError(
        const FeastException(
          'The feast planner stopped before it finished. Try again',
        ),
      ),
    ),
    cancelOnError: true,
  );
  waitAgain();
  return result.future;
}

/// What a failure body (`{error, code?}`, before the stream or as its `error`
/// event) says, as a [FeastException]. [status] is the HTTP status when the
/// failure came before the stream, for a body that says nothing.
FeastException feastFailure(Object? body, {int? status}) {
  final problem = ClaudeProblem.inBody(body);
  if (problem != null) {
    return FeastException(problem.message, code: problem.code);
  }
  if (body is Map && body['error'] is String) {
    final code = body['code'];
    return FeastException(
      body['error'] as String,
      code: code is String ? code : null,
    );
  }
  return FeastException(switch (status) {
    0 => 'The feast planner could not be reached. Check the connection',
    504 || 408 => 'The feast planner ran out of time. Try again',
    null => 'The feast planner could not finish. Try again',
    _ => 'The feast planner could not answer (HTTP $status)',
  });
}

Map<String, Object?> _objectFrom(String data) {
  final Object? decoded;
  try {
    decoded = jsonDecode(data);
  } on FormatException {
    throw const FeastException(_unreadable);
  }
  if (decoded is! Map) throw const FeastException(_unreadable);
  return Map<String, Object?>.from(decoded);
}

class EdgeFeastRelay implements FeastRelay {
  const EdgeFeastRelay({
    required FunctionsClient functions,
    Duration silence = feastSilenceTimeout,
    Duration total = feastTotalTimeout,
  }) : _functions = functions,
       _silence = silence,
       _total = total;

  final FunctionsClient _functions;
  final Duration _silence;
  final Duration _total;

  @override
  Future<FeastBreakdownReply> breakdown(Map<String, Object?> recipe) async {
    final result = await _call({'mode': 'breakdown', 'recipe': recipe});
    final breakdown = result['breakdown'];
    final stop = result['stop_reason'];
    return (
      breakdown: breakdown is Map ? Map<String, Object?>.from(breakdown) : null,
      stopReason: stop is String ? stop : 'end_turn',
      usage: _usageOf(result),
    );
  }

  @override
  Future<FeastCollateReply> collate(
    List<Map<String, Object?>> messages, {
    required int round,
  }) async {
    final result = await _call({
      'mode': 'collate',
      'messages': messages,
      'round': round,
    });
    final content = result['content'];
    final stop = result['stop_reason'];
    if (content is! List) throw const FeastException(_unreadable);
    return (
      content: [
        for (final block in content)
          if (block is Map) Map<String, Object?>.from(block),
      ],
      stopReason: stop is String ? stop : 'end_turn',
      usage: _usageOf(result),
    );
  }

  Map<String, Object?> _usageOf(Map<String, Object?> result) {
    final usage = result['usage'];
    return usage is Map ? Map<String, Object?>.from(usage) : const {};
  }

  /// One call, its `result` event's data. Every failure is a
  /// [FeastException].
  Future<Map<String, Object?>> _call(Map<String, Object?> body) async {
    try {
      return await _stream(body).timeout(_total);
    } on TimeoutException {
      throw FeastException(
        'The feast planner was still working after '
        '${_total.inMinutes} minutes. Try again',
        code: feastTooLong,
      );
    }
  }

  Future<Map<String, Object?>> _stream(Map<String, Object?> body) async {
    final FunctionResponse response;
    try {
      response = await _functions.invoke('feast', body: body);
    } on FunctionException catch (e) {
      throw feastFailure(e.details, status: e.status);
    }
    final data = response.data;
    if (data is! Stream<List<int>>) throw const FeastException(_unreadable);
    return readFeastStream(data, silence: _silence);
  }
}
