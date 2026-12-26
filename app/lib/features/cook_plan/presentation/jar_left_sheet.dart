/// *What's left*: puts right the count of one jar made ahead, for what was
/// used outside the plan. Typing none is saying it is all gone.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/units/number_format.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/write.dart';
import '../data/cook_plan_providers.dart';
import '../domain/jar_count.dart';
import 'made_batch_format.dart';

/// Opens *What's left* on [count]. Resolves to true when the household says
/// there is none, which is the caller's *All gone* to write.
Future<bool> showJarLeftSheet(BuildContext context, JarCount count) async {
  final gone = await showAnsiSheet<bool>(
    context: context,
    builder: (_) => _JarLeftSheet(count: count),
  );
  return gone ?? false;
}

class _JarLeftSheet extends HookConsumerWidget {
  const _JarLeftSheet({required this.count});

  final JarCount count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jar = count.jar;
    // Each way a batch is said, or batches for a recipe that says none.
    final ways = [
      for (final y in jar.yields) (word: y.unit.label, perBatch: y.qty),
      if (jar.yields.isEmpty) (word: 'batches', perBatch: 1.0),
    ];
    final way = useState(0);
    final field = useTextEditingController(
      text: jarAmountNumber(jar, count.left),
    );
    useListenable(field);
    final saving = useState(false);
    final typed = parseAmount(field.text);
    final ok = typed != null && typed.isFinite && typed >= 0;
    final perBatch = ways[way.value].perBatch;

    Future<void> save() async {
      if (saving.value || !ok) return;
      if (typed == 0) {
        popIfCurrent<bool>(context, true);
        return;
      }
      saving.value = true;
      final repo = ref.read(madeBatchRepositoryProvider);
      final saved = await ref.writeOk(
        context,
        'change what’s left of the ${jar.title}',
        () => repo.setLeft(jar.id, typed / perBatch),
      );
      if (!context.mounted) return;
      if (!saved) {
        saving.value = false;
        return;
      }
      popIfCurrent<bool>(context, false);
    }

    return AnsiSheetShell(
      title: 'What’s left',
      subtitle: jar.title,
      centerTitle: false,
      dismiss: AnsiSheetDismiss.none,
      topPadding: 16,
      children: [
        const SizedBox(height: 14),
        Row(
          children: [
            SizedBox(
              width: 110,
              child: FTextField(
                key: const ValueKey('jar-left'),
                autofocus: true,
                // A text keyboard: iOS's numeric pads have no `/`, so `1/2`
                // could not be typed.
                keyboardType: TextInputType.text,
                control: FTextFieldControl.managed(controller: field),
                onSubmit: (_) => save(),
              ),
            ),
            const SizedBox(width: 10),
            if (ways.length == 1)
              Text(ways.single.word, style: ansiMono(size: 14))
            else
              for (final (i, w) in ways.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                AnsiChip(
                  label: w.word,
                  mono: true,
                  selected: way.value == i,
                  onTap: () {
                    if (way.value == i) return;
                    // The same food, said the other way.
                    if (ok) {
                      field.text = aboutNumber(
                        typed / perBatch * w.perBatch,
                        jar.yields[i].unit,
                      );
                    }
                    way.value = i;
                  },
                ),
              ],
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Dishes you tick after this still come off it.',
          style: ansiMono(size: 11, color: AnsiColors.muted),
        ),
        const SizedBox(height: 16),
        FButton(
          onPress: ok && !saving.value ? save : null,
          child: Text(typed == 0 ? 'All gone' : 'Save'),
        ),
      ],
    );
  }
}
