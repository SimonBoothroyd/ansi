/// A clash: the only thing Claude asks. Tap an answer and it's sent; there's
/// no OK. *Something else* takes typing, so it has its own send. *Later*
/// shuts the sheet and keeps everything.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_tap.dart';
import '../domain/feast_collation.dart';
import 'feast_planning_view.dart';

/// Shows [question]; resolves to the answer, or null for *Later*.
Future<String?> showFeastQuestionSheet(
  BuildContext context,
  FeastQuestion question,
) => showAnsiSheet<String>(
  context: context,
  builder: (_) => FeastQuestionSheet(question: question),
);

class FeastQuestionSheet extends HookWidget {
  const FeastQuestionSheet({required this.question, super.key});

  final FeastQuestion question;

  @override
  Widget build(BuildContext context) {
    final other = useTextEditingController();
    final typing = useState(false);
    final text = useValueListenable(other).text.trim();

    void send(String answer) => Navigator.of(context).pop(answer);

    return AnsiSheetShell(
      title: feastTopicLabel(question.topic),
      centerTitle: false,
      dismiss: AnsiSheetDismiss.none,
      scrollable: true,
      children: [
        const SizedBox(height: 8),
        Text(question.question, style: ansiSans(size: 15)),
        const SizedBox(height: 14),
        for (final (i, o) in question.options.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AnsiTap(
              key: ValueKey('feast-option-$i'),
              onTap: () => send(o.label),
              child: Container(
                // The tap target centres its child: the card is the row.
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AnsiColors.surface,
                  border: Border.all(color: AnsiColors.line),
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
                  ],
                ),
              ),
            ),
          ),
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
        else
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
        const SizedBox(height: 10),
        FButton(
          key: const ValueKey('feast-later'),
          variant: FButtonVariant.ghost,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
      ],
    );
  }
}
