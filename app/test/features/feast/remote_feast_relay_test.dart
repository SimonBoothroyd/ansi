/// The `feast` function as the app hears it: the event stream, the two
/// waits the app holds over it, and every failure as a sentence with the
/// function's code beside it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/account/domain/claude_key_repository.dart';
import 'package:ansi/features/feast/data/remote_feast_relay.dart';
import 'package:ansi/features/feast/domain/feast_relay.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _frame(String event, Object data) =>
    'event: $event\ndata: ${jsonEncode(data)}\n\n';

const _breakdown = <String, Object?>{'dish': 'gravy', 'tasks': <Object?>[]};

Stream<List<int>> _bytes(List<String> frames) =>
    Stream.fromIterable([for (final f in frames) utf8.encode(f)]);

/// A relay over a fake function, recording what each call sent.
({EdgeFeastRelay relay, List<Map<String, Object?>> sent}) _relay(
  Future<http.Response> Function(http.Request request) respond,
) {
  final sent = <Map<String, Object?>>[];
  final functions = FunctionsClient(
    'https://example.test/functions/v1',
    const {},
    httpClient: MockClient((request) {
      sent.add(jsonDecode(request.body) as Map<String, Object?>);
      return respond(request);
    }),
  );
  addTearDown(functions.dispose);
  return (relay: EdgeFeastRelay(functions: functions), sent: sent);
}

Future<http.Response> _stream(List<String> frames) async => http.Response(
  frames.join(),
  200,
  headers: const {'content-type': 'text/event-stream'},
);

Future<http.Response> _json(int status, Map<String, Object?> body) async =>
    http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

Matcher _feastError(Object message, {String? code}) => isA<FeastException>()
    .having((e) => e.message, 'message', message)
    .having((e) => e.code, 'code', code);

/// A `FEAST_APP_*_MS` constant from the function, in milliseconds.
int _appMs(String name) {
  final source = File(
    '../supabase/functions/feast/index.ts',
  ).readAsStringSync();
  final m = RegExp('export const $name = ([0-9_]+);').firstMatch(source);
  expect(m, isNotNull, reason: '$name moved out of feast/index.ts');
  return int.parse(m!.group(1)!.replaceAll('_', ''));
}

void main() {
  group('the event stream', () {
    test('heartbeats, then the result', () async {
      final result = await readFeastStream(
        _bytes([
          _frame('heartbeat', {'elapsed_ms': 0}),
          _frame('heartbeat', {'elapsed_ms': 10000}),
          _frame('result', {
            'breakdown': _breakdown,
            'stop_reason': 'end_turn',
            'usage': <String, Object?>{},
          }),
        ]),
      );
      expect(result['breakdown'], _breakdown);
    });

    test('an event it does not know is passed over', () async {
      final result = await readFeastStream(
        _bytes([
          _frame('stage', {'stage': 'thinking'}),
          _frame('result', {'breakdown': null, 'stop_reason': 'refusal'}),
        ]),
      );
      expect(result['stop_reason'], 'refusal');
    });

    test("a household-key error says so in the key's words", () {
      expect(
        readFeastStream(
          _bytes([
            _frame('heartbeat', {'elapsed_ms': 0}),
            _frame('error', {'error': 'no key', 'code': 'no_credit'}),
          ]),
        ),
        throwsA(_feastError(ClaudeProblem.noCredit.message, code: 'no_credit')),
      );
    });

    test("any other error is the function's own sentence", () {
      expect(
        readFeastStream(
          _bytes([
            _frame('error', {'error': 'the feast could not be planned'}),
          ]),
        ),
        throwsA(_feastError('the feast could not be planned')),
      );
    });

    test('a frame it cannot read, or an end with no result, is a failure', () {
      expect(
        readFeastStream(_bytes(['event: result\ndata: {nope\n\n'])),
        throwsA(isA<FeastException>()),
      );
      expect(
        readFeastStream(
          _bytes([
            _frame('heartbeat', {'elapsed_ms': 0}),
          ]),
        ),
        throwsA(_feastError(contains('stopped before it finished'))),
      );
    });

    test('silence past the rung gives up; a heartbeat restarts it', () {
      fakeAsync((async) {
        final controller = StreamController<List<int>>();
        Object? error;
        Map<String, Object?>? result;
        readFeastStream(
          controller.stream,
        ).then<void>((r) => result = r, onError: (Object e) => error = e);
        // Each heartbeat lands inside the rung, so four of them carry the
        // call well past it.
        for (var i = 0; i < 4; i++) {
          async.elapse(const Duration(seconds: 40));
          controller.add(utf8.encode(_frame('heartbeat', {'elapsed_ms': i})));
          async.flushMicrotasks();
        }
        expect(error, isNull);
        expect(result, isNull);
        async.elapse(feastSilenceTimeout);
        expect(
          error,
          _feastError(contains('stopped answering'), code: feastTooLong),
        );
        unawaited(controller.close());
      });
    });
  });

  group('the waits mirror the function', () {
    test('silence is FEAST_APP_SILENCE_MS', () {
      expect(
        feastSilenceTimeout.inMilliseconds,
        _appMs('FEAST_APP_SILENCE_MS'),
      );
    });

    test('the whole call is FEAST_APP_TOTAL_MS', () {
      expect(feastTotalTimeout.inMilliseconds, _appMs('FEAST_APP_TOTAL_MS'));
    });
  });

  group('a breakdown call', () {
    test(
      'sends the recipe as the function takes it, and reads the reply',
      () async {
        final (:relay, :sent) = _relay(
          (_) => _stream([
            _frame('heartbeat', {'elapsed_ms': 0}),
            _frame('result', {
              'breakdown': _breakdown,
              'stop_reason': 'end_turn',
              'usage': <String, Object?>{},
            }),
          ]),
        );
        final reply = await relay.breakdown({
          'dish': 'gravy',
          'required_sources': ['step:gravy.1'],
        });
        expect(sent.single, {
          'mode': 'breakdown',
          'recipe': {
            'dish': 'gravy',
            'required_sources': ['step:gravy.1'],
          },
        });
        expect(reply.breakdown, _breakdown);
        expect(reply.stopReason, 'end_turn');
      },
    );

    test('a refusal comes back as no breakdown', () async {
      final (:relay, sent: _) = _relay(
        (_) => _stream([
          _frame('result', {'breakdown': null, 'stop_reason': 'refusal'}),
        ]),
      );
      final reply = await relay.breakdown({'dish': 'gravy'});
      expect(reply.breakdown, isNull);
      expect(reply.stopReason, 'refusal');
    });

    test('a failure before the stream keeps its code', () async {
      final (:relay, sent: _) = _relay(
        (_) => _json(403, {'error': 'no key', 'code': 'no_key'}),
      );
      await expectLater(
        relay.breakdown({'dish': 'gravy'}),
        throwsA(_feastError(ClaudeProblem.noKey.message, code: 'no_key')),
      );
    });

    test("the turn cap is the function's sentence, with its code", () async {
      final (:relay, sent: _) = _relay(
        (_) => _json(422, {
          'error': 'The planner has taken its turns',
          'code': 'turn_cap',
        }),
      );
      await expectLater(
        relay.breakdown({'dish': 'gravy'}),
        throwsA(
          _feastError('The planner has taken its turns', code: 'turn_cap'),
        ),
      );
    });

    test('a bare status, or no answer at all, says which', () async {
      final (relay: gateway, sent: _) = _relay(
        (_) async => http.Response('', 504),
      );
      await expectLater(
        gateway.breakdown({'dish': 'gravy'}),
        throwsA(_feastError('The feast planner ran out of time. Try again')),
      );
      final (relay: offline, sent: _) = _relay(
        (_) => throw const SocketException('no route'),
      );
      await expectLater(
        offline.breakdown({'dish': 'gravy'}),
        throwsA(_feastError(contains('could not be reached'))),
      );
    });

    test('the whole call gives up at the total wait', () {
      fakeAsync((async) {
        final functions = FunctionsClient(
          'https://example.test/functions/v1',
          const {},
          httpClient: MockClient.streaming((request, body) async {
            // Heartbeats forever: never silent, never done.
            final beats = Stream<List<int>>.periodic(
              const Duration(seconds: 10),
              (i) => utf8.encode(_frame('heartbeat', {'elapsed_ms': i})),
            );
            return http.StreamedResponse(
              beats,
              200,
              headers: const {'content-type': 'text/event-stream'},
            );
          }),
        );
        Object? error;
        EdgeFeastRelay(
          functions: functions,
        ).breakdown({'dish': 'gravy'}).catchError((Object e) {
          error = e;
          return (
            breakdown: null,
            stopReason: '',
            usage: const <String, Object?>{},
          );
        });
        async.elapse(feastTotalTimeout - const Duration(seconds: 1));
        expect(error, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(
          error,
          _feastError(
            contains('still working after 6 minutes'),
            code: feastTooLong,
          ),
        );
        functions.dispose();
      });
    });
  });
}
