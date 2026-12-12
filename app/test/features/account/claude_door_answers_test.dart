/// What each Claude door says when its function answers with one of the key
/// codes (`no_key`, `key_refused`, `no_credit`, `busy`, `key_unreadable`):
/// the key's own sentence, the same at all four, whether the code comes as a
/// JSON refusal or, for the two streamed functions, as an `error` event.
library;

import 'dart:convert';
import 'dart:io';

import 'package:ansi/features/account/domain/claude_key_repository.dart';
import 'package:ansi/features/ask/data/remote_ask_repository.dart';
import 'package:ansi/features/ask/domain/ask_repository.dart';
import 'package:ansi/features/import/data/remote_import_repository.dart';
import 'package:ansi/features/import/domain/commit_payload.dart';
import 'package:ansi/features/import/domain/import_repository.dart';
import 'package:ansi/features/import/domain/reconciliation_payload.dart';
import 'package:ansi/features/ingredients/data/remote_label_repository.dart';
import 'package:ansi/features/receipts/data/remote_receipt_repository.dart';
import 'package:ansi/features/receipts/domain/receipt_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _UnusedCommit implements ImportRepository {
  @override
  Future<ReconciliationPayload> startImport(
    ImportSource source, {
    void Function(ImportProgress)? onProgress,
  }) => throw UnimplementedError();

  @override
  Future<String> commit(CommitPayload payload) => throw UnimplementedError();
}

/// A functions client whose every call is refused with [problem]'s code.
FunctionsClient _refusing(ClaudeProblem problem) {
  final functions = FunctionsClient(
    'https://example.test/functions/v1',
    const {},
    httpClient: MockClient(
      (_) async => http.Response(
        jsonEncode({'error': 'not this sentence', 'code': problem.code}),
        problem == ClaudeProblem.busy ? 429 : 402,
        headers: const {'content-type': 'application/json'},
      ),
    ),
  );
  addTearDown(functions.dispose);
  return functions;
}

Stream<List<int>> _errorEvent(ClaudeProblem problem) => Stream.value(
  utf8.encode(
    'event: error\n'
    'data: ${jsonEncode({'error': 'x', 'code': problem.code})}\n\n',
  ),
);

Matcher _says(ClaudeProblem problem) =>
    throwsA(predicate((e) => '$e' == problem.message, problem.message));

void main() {
  late String photo;

  setUpAll(() {
    final dir = Directory.systemTemp.createTempSync('claude-doors');
    photo = '${dir.path}/label.jpg';
    File(photo).writeAsBytesSync([1, 2, 3]);
  });

  for (final problem in ClaudeProblem.values) {
    group(problem.code, () {
      test('recipe import', () async {
        final repo = EdgeImportRepository(
          functions: _refusing(problem),
          commitDelegate: _UnusedCommit(),
        );
        await expectLater(
          repo.startImport(const ImportFromUrl('https://x.test/r')),
          _says(problem),
        );
        await expectLater(
          readImportStream(_errorEvent(problem)),
          throwsA(isA<ClaudeKeyException>()),
        );
      });

      test('receipt scan', () async {
        final repo = EdgeReceiptRepository(functions: _refusing(problem));
        await expectLater(
          repo.readReceipt(ReceiptPhotos([photo])),
          _says(problem),
        );
        await expectLater(
          readReceiptStream(_errorEvent(problem)),
          _says(problem),
        );
      });

      test('label read', () async {
        final repo = EdgeLabelRepository(functions: _refusing(problem));
        await expectLater(repo.readLabel(photo), _says(problem));
      });

      test('Ask', () async {
        final repo = EdgeAskRepository(functions: _refusing(problem));
        await expectLater(
          repo.turn(const [
            {'role': 'user', 'content': 'hi'},
          ]),
          throwsA(
            isA<AskException>().having(
              (e) => e.message,
              'message',
              problem.message,
            ),
          ),
        );
      });
    });
  }
}
