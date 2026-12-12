/// The household's own Claude key, as the phone sees it: a status and the
/// key's last four characters, never the key. Pure Dart.
///
/// The key pays for the four Claude features (recipe import, receipt
/// scanning, label reading and Ask). It is set from Account and held sealed
/// on the server; only its status syncs, on the household's `family` row
/// (`docs/design-docs/households-and-homes.md` §6).
library;

/// Where the household's key stands.
enum ClaudeKeyState {
  none,
  set,

  /// Anthropic refused it (401 or 403).
  refused,

  /// Its Anthropic account is out of credit.
  noCredit,

  /// The server can no longer open it, and it has to be pasted again.
  unreadable;

  /// The synced column's word. Anything this build does not know reads as
  /// [none].
  static ClaudeKeyState fromWire(String? word) => switch (word) {
    'set' => set,
    'refused' => refused,
    'no_credit' => noCredit,
    'unreadable' => unreadable,
    _ => none,
  };
}

/// The household's key: its [state] and, while there is one, its [last4].
class ClaudeKey {
  const ClaudeKey({required this.state, this.last4});

  static const ClaudeKey none = ClaudeKey(state: ClaudeKeyState.none);

  final ClaudeKeyState state;
  final String? last4;

  /// There is a key on the server, working or not.
  bool get isSet => state != ClaudeKeyState.none;

  /// The status line: `set · ends in ab12`, `refused by Anthropic`, `out of
  /// credit`, `paste it again`, or `none`.
  String get status => switch (state) {
    ClaudeKeyState.none => 'none',
    ClaudeKeyState.set => last4 == null ? 'set' : 'set · ends in $last4',
    ClaudeKeyState.refused => 'refused by Anthropic',
    ClaudeKeyState.noCredit => 'out of credit',
    ClaudeKeyState.unreadable => 'paste it again',
  };
}

/// Why a Claude feature could not run, as the functions name it in their
/// error body's `code`. Each carries the sentence every door shows.
enum ClaudeProblem {
  noKey(
    'no_key',
    'Your household has no Claude key yet. Set one up in Account.',
  ),
  refused(
    'key_refused',
    'Your household’s Claude key was refused. Set a new one in Account.',
  ),
  noCredit(
    'no_credit',
    'Your household’s Claude key is out of credit. '
        'Add credit in the Anthropic console.',
  ),
  // A workspace's own monthly limit may answer as busy too.
  busy(
    'busy',
    'Claude is busy, or your Ansi workspace has reached its monthly limit. '
        'Try again in a minute, or check the limit in the Anthropic console.',
  ),
  unreadable(
    'key_unreadable',
    'Ansi can no longer read your household’s Claude key. '
        'Paste it again in Account.',
  );

  const ClaudeProblem(this.code, this.message);

  /// The functions' word for it.
  final String code;

  /// The sentence for the person.
  final String message;

  /// The problem [code] names, or null for none this build knows.
  static ClaudeProblem? fromWire(Object? code) {
    for (final p in values) {
      if (p.code == code) return p;
    }
    return null;
  }

  /// The problem a function's error body names in its `code`, or null when
  /// it names none (the body is not a map, or the failure is another kind).
  static ClaudeProblem? inBody(Object? body) =>
      body is Map ? fromWire(body['code']) : null;
}

/// A Claude feature, or setting the key, could not run because of the key.
/// Its [message] is the sentence the person is shown.
class ClaudeKeyException implements Exception {
  const ClaudeKeyException(this.problem);

  final ClaudeProblem problem;

  String get message => problem.message;

  @override
  String toString() => message;
}

/// The household's key. Write-only: nothing here returns the key.
abstract interface class ClaudeKeyRepository {
  /// The key's status, live, from the synced household row. Null until that
  /// row has arrived, which is not the same as no key.
  Stream<ClaudeKey?> watchKey();

  /// Checks [key] with Anthropic and, when it is accepted, seals it on the
  /// server in place of any key before. Online-only. A key Anthropic refuses
  /// throws [ClaudeKeyException] with [ClaudeProblem.refused] and stores
  /// nothing; a server that cannot be reached throws as it does.
  Future<void> setKey(String key);

  /// Deletes the household's key from the server. Online-only.
  Future<void> removeKey();
}
