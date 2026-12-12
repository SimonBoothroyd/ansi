/// `/account/claude`: the household's own Claude key. Its status, a
/// write-only field to paste a new one, Remove, and how to get one.
///
/// Nothing here ever shows the key: the field starts empty and is cleared
/// once the key has gone up, and the status comes back by sync, as its last
/// four characters. Setting and removing are server calls.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/claude_how_to.dart';
import '../data/household_providers.dart';
import '../domain/claude_key_repository.dart';

/// The route Account's Claude row and the how-to sheet open.
const kClaudeRoute = '/account/claude';

/// The status's colour: herb when it works, amber when it needs a hand.
Color claudeStatusColor(ClaudeKey key) => switch (key.state) {
  ClaudeKeyState.set => AnsiColors.herbDeep,
  ClaudeKeyState.none => AnsiColors.muted,
  ClaudeKeyState.refused ||
  ClaudeKeyState.noCredit ||
  ClaudeKeyState.unreadable => AnsiColors.cautionInk,
};

class ClaudeView extends ConsumerStatefulWidget {
  const ClaudeView({super.key});

  @override
  ConsumerState<ClaudeView> createState() => _ClaudeViewState();
}

class _ClaudeViewState extends ConsumerState<ClaudeView> {
  final _field = TextEditingController();

  /// The last thing a set or a remove said, in place of the field's note.
  String? _said;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The button reads the field, so it redraws as it is typed in.
    _field.addListener(_redraw);
  }

  void _redraw() => setState(() {});

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  /// Runs one server call and says how it went under the field. [repo] is
  /// read before any await, so a confirm in between cannot strand it.
  Future<void> _run(
    ClaudeKeyRepository repo,
    Future<void> Function(ClaudeKeyRepository repo) call, {
    required String done,
  }) async {
    if (mounted) {
      setState(() {
        _busy = true;
        _said = null;
      });
    }
    String said;
    var failed = true;
    try {
      await call(repo);
      said = done;
      failed = false;
    } on ClaudeKeyException catch (e) {
      said = e.problem == ClaudeProblem.refused
          ? 'Anthropic didn’t accept that key.'
          : e.message;
    } on Exception {
      said = 'Couldn’t reach the server. Try again when you’re online.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _said = said;
      _failed = failed;
      if (!failed) _field.clear();
    });
  }

  Future<void> _save() async {
    final key = _field.text.trim();
    if (_busy || key.isEmpty) return;
    await _run(
      ref.read(claudeKeyRepositoryProvider),
      (repo) => repo.setKey(key),
      done: 'Key saved.',
    );
  }

  Future<void> _remove() async {
    if (_busy) return;
    final repo = ref.read(claudeKeyRepositoryProvider);
    final yes = await askAnsi(
      context,
      title: 'Remove the Claude key?',
      body:
          'Recipe import, receipts, labels and Ask stop until someone '
          'sets a new one.',
      confirm: 'Remove',
    );
    if (!yes) return;
    await _run(repo, (repo) => repo.removeKey(), done: 'Key removed.');
  }

  @override
  Widget build(BuildContext context) {
    final key = ref.watch(claudeKeyProvider) ?? ClaudeKey.none;
    final empty = _field.text.trim().isEmpty;
    return FScaffold(
      header: FHeader.nested(
        title: Text('Claude', style: ansiHeaderTitle()),
        prefixes: [
          FHeaderAction.back(
            onPress: () => ansiBack(context, home: '/account'),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const AnsiMicroLabel('Your household’s key'),
          Text(
            key.status,
            key: const ValueKey('claude-status'),
            style: ansiMono(size: 14, color: claudeStatusColor(key)),
          ),
          const SizedBox(height: 14),
          FTextField(
            key: const ValueKey('claude-key-field'),
            hint: key.isSet ? 'Paste a new key' : 'Paste your key',
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            control: FTextFieldControl.managed(controller: _field),
            onSubmit: (_) => unawaited(_save()),
          ),
          const SizedBox(height: 8),
          Text(
            _said ??
                'Held encrypted on Ansi’s server and never shown again. '
                    'Whoever runs that server could still read it.',
            style: ansiSans(
              size: 13,
              color: _said != null && _failed
                  ? AnsiColors.cautionInk
                  : AnsiColors.muted,
            ),
          ),
          const SizedBox(height: 14),
          FButton(
            onPress: _busy || empty ? null : () => unawaited(_save()),
            child: Text(_busy ? 'Checking…' : 'Save key'),
          ),
          if (key.isSet) ...[
            const SizedBox(height: 8),
            FButton(
              variant: FButtonVariant.outline,
              onPress: _busy ? null : () => unawaited(_remove()),
              child: const Text('Remove key'),
            ),
          ],
          const SizedBox(height: 26),
          const AnsiMicroLabel('How to get one'),
          const ClaudeHowTo(),
        ],
      ),
    );
  }
}
