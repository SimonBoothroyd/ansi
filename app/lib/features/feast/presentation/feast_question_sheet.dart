/// A clash: the only thing Claude asks, one question for a stretch of the
/// day, said under the sheet's title (*12:50 to 14:00*). Each option is a
/// whole plan for the stretch: a few words, a sentence, and a line per dish
/// in it (*Nut roast · 12:50–13:50 · 200° for 60 min*). What earlier answers
/// settled is above the question, so a later one is read with them.
///
/// Tap an answer and it's sent; there's no OK. The tapped option shows
/// *Sending…* until the server has it, and the sheet closes then. A send
/// that fails keeps the sheet open and the answer chosen, says *Couldn't
/// reach Ansi. Your answer is still here.* under it, and *Send* sends the
/// same reply again. *Something else* takes typing, so it has its own send.
/// *Later* shuts the sheet and keeps everything; *Stop planning* stops it.
/// The same sheet shows on every device of the home, and the first answer
/// is kept.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_spinner.dart';
import '../../../shared/ansi_tap.dart';
import 'feast_planning_controller.dart';
import 'feast_planning_view.dart';

/// What the cook did with the sheet.
sealed class FeastQuestionReply {
  const FeastQuestionReply();
}

/// *Stop planning*.
final class FeastStopPressed extends FeastQuestionReply {
  const FeastStopPressed();
}

/// Shows [question] of feast [feastId]; resolves to *Stop planning*, or
/// null for *Later* and for a sheet the screen closed because the question
/// was answered, here or on another device. [onShown] is given the sheet's
/// own context, so the screen can close it.
Future<FeastQuestionReply?> showFeastQuestionSheet(
  BuildContext context,
  String feastId,
  FeastQuestion question, {
  void Function(BuildContext sheet)? onShown,
}) => showAnsiSheet<FeastQuestionReply>(
  context: context,
  builder: (sheet) {
    onShown?.call(sheet);
    return FeastQuestionSheet(feastId: feastId, question: question);
  },
);

class FeastQuestionSheet extends HookConsumerWidget {
  const FeastQuestionSheet({
    required this.feastId,
    required this.question,
    super.key,
  });

  final String feastId;
  final FeastQuestion question;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = useTextEditingController();
    final typing = useState(false);
    final text = useValueListenable(other).text.trim();
    final provider = feastPlanningControllerProvider(feastId);
    final screen = ref.watch(provider);
    // What earlier answers settled, shown above a later question.
    final settled = switch (screen.state) {
      FeastPlanningTimings(:final answers) => answers,
      _ => const <FeastAnswerRow>[],
    };
    final pending = switch (screen.send) {
      final FeastSend s when s.kind == FeastReplyKind.answer => s,
      _ => null,
    };
    // The answer that could not be sent, still chosen.
    final unsent = pending != null && !pending.sending ? pending.label : null;
    final unsentOption =
        unsent != null && question.options.any((o) => o.label == unsent);

    void send(String answer) {
      if (!screen.canSend) return;
      unawaited(ref.read(provider.notifier).answer(answer));
    }

    /// The option's foot while it is with the server: *Sending…*.
    Widget? sendingFor(String label) {
      if (pending == null || !pending.sending || pending.label != label) {
        return null;
      }
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            const AnsiSpinner(size: FCircularProgressSizeVariant.xs),
            const SizedBox(width: 8),
            Text(
              'Sending…',
              style: ansiMono(size: 11, color: AnsiColors.muted),
            ),
          ],
        ),
      );
    }

    /// Said under the answer that could not be sent.
    final unsentLine = Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Text(
        feastAnswerUnsent,
        key: const ValueKey('feast-answer-unsent'),
        style: ansiSans(size: 13, color: AnsiColors.cautionInk),
      ),
    );

    return AnsiSheetShell(
      title: feastTopicLabel(question.topic),
      centerTitle: false,
      dismiss: AnsiSheetDismiss.none,
      scrollable: true,
      children: [
        if (question.when.isNotEmpty)
          Text(
            feastWhenWords(question.when),
            key: const ValueKey('feast-question-when'),
            style: ansiMono(size: 11, color: AnsiColors.cautionInk),
          ),
        if (settled.isNotEmpty) ...[
          const SizedBox(height: 10),
          FeastSettledCard(settled),
        ],
        const SizedBox(height: 8),
        Text(question.question, style: ansiSans(size: 15)),
        const SizedBox(height: 14),
        for (final (i, o) in question.options.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Opacity(
              // While one is sending, the others dim.
              opacity:
                  pending != null && pending.sending && pending.label != o.label
                  ? 0.45
                  : 1,
              child: AnsiTap(
                key: ValueKey('feast-option-$i'),
                onTap: () => send(o.label),
                child: Container(
                  // The tap target centres its child: the card is the row.
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: unsent == o.label
                        ? AnsiColors.herbSoft
                        : AnsiColors.surface,
                    border: Border.all(
                      color: unsent == o.label
                          ? AnsiColors.herb
                          : AnsiColors.line,
                    ),
                    borderRadius: BorderRadius.circular(AnsiRadii.box),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.label,
                        style: ansiSans(size: 15, weight: FontWeight.w600),
                      ),
                      if (o.description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          o.description,
                          style: ansiSans(size: 13, color: AnsiColors.muted),
                        ),
                      ],
                      if (o.lines.isNotEmpty) FeastOptionLines(o.lines),
                      ?sendingFor(o.label),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (unsentOption) ...[
          unsentLine,
          FButton(
            key: const ValueKey('feast-answer-send'),
            onPress: screen.canSend ? () => send(unsent) : null,
            child: const Text('Send'),
          ),
          const SizedBox(height: 8),
        ],
        if (!typing.value)
          AnsiTap(
            key: const ValueKey('feast-something-else'),
            onTap: () => typing.value = true,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Something else',
                style: ansiSans(size: 15, color: AnsiColors.herbDeep),
              ),
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: FTextField(
                  key: const ValueKey('feast-other'),
                  autofocus: true,
                  hint: 'Say what you’d do',
                  textInputAction: TextInputAction.send,
                  onSubmit: (v) {
                    if (v.trim().isNotEmpty) send(v.trim());
                  },
                  control: FTextFieldControl.managed(controller: other),
                ),
              ),
              const SizedBox(width: 8),
              FButton.icon(
                key: const ValueKey('feast-other-send'),
                onPress: text.isEmpty ? null : () => send(text),
                child: const Icon(FLucideIcons.send, size: 16),
              ),
            ],
          ),
          ?sendingFor(text),
          if (unsent != null && !unsentOption) unsentLine,
        ],
        const SizedBox(height: 10),
        FButton(
          key: const ValueKey('feast-later'),
          variant: FButtonVariant.ghost,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FButton(
          key: const ValueKey('feast-question-stop'),
          variant: FButtonVariant.ghost,
          onPress: () => Navigator.of(context).pop(const FeastStopPressed()),
          child: Text(
            'Stop planning',
            style: ansiSans(size: 14, color: AnsiColors.muted),
          ),
        ),
      ],
    );
  }
}

/// Said under an answer that could not be sent.
const feastAnswerUnsent = 'Couldn’t reach Ansi. Your answer is still here.';

/// `12:50 to 14:00`, from the stretch as the question gives it.
String feastWhenWords(String when) =>
    when.replaceAll(RegExp(r'\s*[–-]\s*'), ' to ');

/// An option's lines, one per dish in the stretch. A line is the agent's
/// words, `Nut roast · 12:50–13:50 · 200° for 60 min`: the part before the
/// first ` · ` is drawn as the dish, the next as its times, the rest as said.
class FeastOptionLines extends StatelessWidget {
  const FeastOptionLines(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.only(top: 6),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AnsiColors.line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final line in lines) _line(line)],
    ),
  );

  Widget _line(String line) {
    final parts = line.split(' · ');
    if (parts.length < 2) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(line, style: ansiSans(size: 12.5)),
      );
    }
    final rest = parts.length > 2 ? parts.sublist(2).join(' · ') : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  parts[0],
                  style: ansiSans(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: AnsiColors.herbDeep,
                  ),
                ),
                Text(
                  parts[1],
                  style: ansiMono(size: 10.5, color: AnsiColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(rest, style: ansiSans(size: 12.5))),
        ],
      ),
    );
  }
}

/// What the cook's earlier answers settled, above a later question: each
/// answer with its question's stretch and who chose it.
class FeastSettledCard extends StatelessWidget {
  const FeastSettledCard(this.answers, {super.key});

  final List<FeastAnswerRow> answers;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('feast-settled'),
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    decoration: BoxDecoration(
      color: AnsiColors.paper,
      border: Border.all(color: AnsiColors.line),
      borderRadius: BorderRadius.circular(AnsiRadii.box),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SETTLED',
          style: ansiMono(
            size: 10,
            color: AnsiColors.muted,
            letterSpacing: 1.2,
          ),
        ),
        for (final a in answers)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    FLucideIcons.check,
                    size: 14,
                    color: AnsiColors.herb,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.answer,
                        style: ansiSans(size: 13.5, weight: FontWeight.w600),
                      ),
                      Text(
                        [
                          feastTopicLabel(a.topic),
                          if (a.when.isNotEmpty) feastWhenWords(a.when),
                          a.who,
                        ].join(' · '),
                        style: ansiSans(size: 12, color: AnsiColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
