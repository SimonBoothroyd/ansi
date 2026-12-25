/// What a tap on the plan's page does on the feast's day, and the one line it
/// says when it moved dinner.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/write.dart';
import '../../planning/presentation/week_view_models.dart';
import '../data/feast_providers.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';
import '../domain/feast_steps.dart';

/// How much longer *+5 min* gives something whose time is up.
const kFeastMoreMinutes = 5;

/// How many minutes a line that dinner moved stays.
const _saidFor = 5;

/// What a change did, with its *Undo*: `Nut roast in 6 min late, so
/// dinner's at` 14:06.
@immutable
class FeastSaid {
  const FeastSaid({
    required this.words,
    required this.undo,
    this.time,
    this.at,
  });

  /// Everything up to [time], when it says one.
  final String words;
  final int? time;

  /// Takes the change back.
  final void Function(BuildContext context, WidgetRef ref) undo;

  /// The minute it was said, after which it goes by itself; null stays until
  /// the next one.
  final int? at;

  bool isStale(int? now) => at != null && now != null && now - at! >= _saidFor;
}

/// The page's taps, worked out from the kitchen as it stands.
class FeastHands {
  const FeastHands({
    required this.context,
    required this.ref,
    required this.feastId,
    required this.day,
    required this.said,
  });

  final BuildContext context;
  final WidgetRef ref;
  final String feastId;
  final FeastDay day;

  /// Where a tap that moved dinner says so.
  final ValueNotifier<FeastSaid?> said;

  /// [step]'s button, or a tick.
  void act(FeastStep step) {
    final at = ref.read(clockProvider)();
    final kitchen = day.at(at);
    final tap = feastTapOf(step, kitchen);
    final repo = ref.read(feastRepositoryProvider);
    unawaited(
      _say(
        ref.writeOk(
          context,
          step.starts ? 'start that' : 'tick that off',
          () => repo.tap(feastId, tap, at: at),
        ),
        tap.slip == 0
            ? null
            : FeastSaid(
                words: feastSlipSaid(step, lateBy: kitchen.now - step.at),
                time: day.setup.serveAt + tap.slip,
                at: kitchen.now,
                undo: (context, ref) => unawaited(
                  ref.write(
                    context,
                    'undo that',
                    () => repo.untap(feastId, tap),
                  ),
                ),
              ),
      ),
    );
  }

  /// Takes [step] back.
  void undo(FeastStep step) {
    final tap = feastUndoOf(step, day.at(ref.read(clockProvider)()));
    if (tap == null) return;
    final repo = ref.read(feastRepositoryProvider);
    unawaited(
      _say(
        ref.writeOk(context, 'undo that', () => repo.untap(feastId, tap)),
        null,
      ),
    );
  }

  /// [kFeastMoreMinutes] more for what [step] takes out.
  void more(FeastStep step) {
    final at = ref.read(clockProvider)();
    final kitchen = day.at(at);
    final task = step.task;
    final minutes = feastExtraMinutes(
      end: day.live.endOf(task, day.day),
      now: at,
      add: kFeastMoreMinutes,
    );
    final move = kitchen.extending(task, minutes);
    final repo = ref.read(feastRepositoryProvider);
    unawaited(() async {
      final id = await ref.write(
        context,
        'give it longer',
        () =>
            repo.extend(feastId, task.id, minutes: minutes, at: at, move: move),
      );
      if (id == null || !context.mounted) return;
      said.value = move.slip == 0
          ? null
          : FeastSaid(
              words: '$kFeastMoreMinutes min more, so dinner’s at',
              time: day.setup.serveAt + move.slip,
              at: kitchen.now,
              undo: (context, ref) => unawaited(
                ref.write(context, 'undo that', () => repo.undoExtend(id)),
              ),
            );
    }());
  }

  /// Once [kept], [line] is what the page says, or nothing.
  Future<void> _say(Future<bool> kept, FeastSaid? line) async {
    if (await kept && context.mounted) said.value = line;
  }
}

/// The line itself: what moved, and *Undo*.
class FeastSaidLine extends ConsumerWidget {
  const FeastSaidLine({
    required this.said,
    this.now,
    this.gap = EdgeInsets.zero,
    super.key,
  });

  final ValueNotifier<FeastSaid?> said;

  /// The feast's minute, which a line goes stale by.
  final int? now;

  /// Room around it, taken only while it shows.
  final EdgeInsets gap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final line = said.value;
    if (line == null || line.isStale(now)) return const SizedBox.shrink();
    final style = ansiSans(size: 14.5);
    return Padding(
      padding: gap,
      child: Container(
        key: const ValueKey('feast-said'),
        decoration: BoxDecoration(
          color: AnsiColors.herbSoft,
          borderRadius: BorderRadius.circular(AnsiRadii.card),
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 0, 11),
                child: Text.rich(
                  TextSpan(
                    style: style,
                    children: [
                      TextSpan(text: line.words),
                      if (line.time case final time?) ...[
                        const TextSpan(text: ' '),
                        TextSpan(
                          text: formatClock(time),
                          style: style.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            GestureDetector(
              key: const ValueKey('feast-said-undo'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                line.undo(context, ref);
                said.value = null;
              },
              child: Semantics(
                button: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  child: Text(
                    'Undo',
                    style: ansiSans(
                      size: 14.5,
                      weight: FontWeight.w600,
                      color: AnsiColors.herbDeep,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
