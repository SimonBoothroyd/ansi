/// The `feast-plan` function's bundle, compiled to JS with `make
/// feast-bundle`: [feastServerCheck] and the rest of `feast_server.dart`,
/// exported on `globalThis` as `ansiFeastCheck`,
/// `ansiFeastBreakdownProblems`, `ansiFeastBreakdownKey`, `ansiFeastDraft`
/// and `ansiFeastBegin`, each a JSON string in and a JSON string out.
library;

import 'dart:js_interop';

import 'feast_server.dart';

@JS('ansiFeastCheck')
external set _exportCheck(JSFunction f);

@JS('ansiFeastBreakdownProblems')
external set _exportProblems(JSFunction f);

@JS('ansiFeastBreakdownKey')
external set _exportKey(JSFunction f);

@JS('ansiFeastDraft')
external set _exportDraft(JSFunction f);

@JS('ansiFeastBegin')
external set _exportBegin(JSFunction f);

JSFunction _export(String Function(String) f) =>
    ((JSString input) => f(input.toDart).toJS).toJS;

void main() {
  _exportCheck = _export(feastServerCheck);
  _exportProblems = _export(feastServerBreakdownProblems);
  _exportKey = _export(feastServerBreakdownKey);
  _exportDraft = _export(feastServerDraft);
  _exportBegin = _export(feastServerBegin);
}
