/// Cook's *Made ahead*: every jar on hand today with about how much is left,
/// each with **All gone**, and the line a batch says under it when it takes
/// one.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/week_shape.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/ansi_toast.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/write.dart';
import '../../account/data/household_providers.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../recipes/presentation/recipe_view_models.dart';
import '../data/cook_plan_providers.dart';
import '../domain/cook_plan.dart';
import '../domain/jar_count.dart';
import '../domain/made_batch.dart';
import 'jar_left_sheet.dart';
import 'leftovers_view.dart' show LeftChip;
import 'made_batch_format.dart';
import 'made_batch_view_models.dart';

/// What was made ahead and is still there, whatever week is on screen: it is
/// the shelf as it stands today. Nothing while the shelf is empty.
class MadeAheadSection extends ConsumerWidget {
  const MadeAheadSection({this.indent = 20, super.key});

  /// The room on either side, to line up with what is above it.
  final double indent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jars = ref.watch(jarsOnHandProvider);
    if (jars.isEmpty) return const SizedBox.shrink();
    final today = ref.watch(todayProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(indent, 22, indent, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Made ahead', style: ansiSerif(size: AnsiType.row)),
          const SizedBox(height: 4),
          for (final count in jars)
            _JarRow(
              key: ValueKey(count.jar.id),
              count: count,
              today: today,
              shape: ref.watch(weekShapeProvider),
            ),
        ],
      ),
    );
  }
}

/// One jar: its dish and dates, then `about 72 g left` as a chip that opens
/// *What's left*, and what is planned from it. A dish that wants more than
/// there is says so in amber.
class _JarRow extends ConsumerWidget {
  const _JarRow({
    required this.count,
    required this.today,
    required this.shape,
    super.key,
  });

  final JarCount count;
  final DateTime today;
  final WeekShape shape;

  MadeBatch get jar => count.jar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final past = jar.pastDateOn(today);
    final left = jarLeftWords(count);
    final short = jarShortWords(count, today, shape);
    final rest = [
      ?jarForWords(count, today, shape),
      ?jarUncountedWords(count),
    ].join(' · ');
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnsiTap(
                  onTap: () => context.pushOnce(recipePageRoute(jar.recipeId)),
                  child: Container(
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          jar.title,
                          style: ansiSans(size: 14, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          onHandWords(jar, today),
                          style: ansiMono(
                            size: 10.5,
                            color: past
                                ? AnsiColors.cautionInk
                                : AnsiColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: LeftChip(
                    words: left,
                    onTap: () => unawaited(_correct(context, ref)),
                  ),
                ),
                if (short != null || rest.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          if (short != null)
                            TextSpan(
                              text: rest.isEmpty ? short : '$short · ',
                              style: const TextStyle(
                                color: AnsiColors.cautionInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          TextSpan(text: rest),
                        ],
                      ),
                      style: ansiMono(size: 10.5, color: AnsiColors.muted),
                    ),
                  ),
              ],
            ),
          ),
          AnsiTap(
            onTap: () => unawaited(_allGone(context, ref)),
            semanticsLabel: '${jar.title} is all gone',
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Text(
              'All gone',
              style: ansiMono(size: 12, color: AnsiColors.herbDeep),
            ),
          ),
        ],
      ),
    );
  }

  /// Puts the count right; none left is *All gone*.
  Future<void> _correct(BuildContext context, WidgetRef ref) async {
    final gone = await showJarLeftSheet(context, count);
    if (gone && context.mounted) await _allGone(context, ref);
  }

  Future<void> _allGone(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(madeBatchRepositoryProvider);
    // Captured before the write: the row is gone by the time the toast is up.
    final container = ProviderScope.containerOf(context, listen: false);
    final host = hostContextOf(context);
    final done = await ref.writeOk(
      context,
      'say the ${jar.title} is all gone',
      () => repo.finishBatch(jar.id),
    );
    if (!done) return;
    showAnsiUndoToast(
      // The host outlives the row.
      // ignore: use_build_context_synchronously
      host.context,
      what: '${jar.title} is all gone.',
      onUndo: () => unawaited(
        container.write(host, 'put it back', () => repo.unfinishBatch(jar.id)),
      ),
    );
  }
}

/// What [session] takes from a jar, a line each ([fromJarLine]).
class FromJarLines extends StatelessWidget {
  const FromJarLines({required this.session, super.key});

  final CookSession session;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final use in session.fromJars)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            fromJarLine(use),
            style: ansiSans(
              size: 11.5,
              color: use.pastDate || use.short > 0
                  ? AnsiColors.cautionInk
                  : AnsiColors.herbDeep,
            ),
          ),
        ),
    ],
  );
}
