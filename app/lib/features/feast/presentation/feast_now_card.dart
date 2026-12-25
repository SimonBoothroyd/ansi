/// The kitchen's one Now card, the soft *After that* card under it on a
/// wide screen, and *Nudge*: what the plan's page says on the feast's day.
///
/// One card for the kitchen, never one per cook: whoever is free takes the
/// next job. What it says is [feastNow]'s reading; here it is only drawn.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/words.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_live.dart';

/// How far a nudge moves the plan, either way.
const kFeastNudgeStep = 5;

const _onDeepMuted = Color(0xFFCFE3D2);
const _barFill = Color(0xFF9FD3A8);
const _overMuted = AnsiColors.cautionLine;

/// A stretch of minutes as the card says it: `4 minutes`, `1 h 20 min`.
String feastSpan(int minutes) {
  if (minutes < 60) return '$minutes ${plural(minutes, 'minute')}';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// The Now card: what the kitchen is doing, or how long is free, and what
/// is next.
class FeastNowCardView extends StatelessWidget {
  const FeastNowCardView({
    required this.card,
    required this.now,
    required this.serveAt,
    this.whole = false,
    super.key,
  });

  final FeastNowCard card;

  /// Minutes since the feast day's midnight.
  final int now;
  final int serveAt;

  /// Says its jobs in full, however long. The phone's card keeps them short:
  /// it is fixed over the steps, which say them whole.
  final bool whole;

  @override
  Widget build(BuildContext context) {
    final over = card.kind == FeastNowKind.over;
    final muted = over ? _overMuted : _onDeepMuted;
    final big = ansiSerif(
      size: AnsiType.title,
      weight: FontWeight.w500,
      color: AnsiColors.surface,
    ).copyWith(fontStyle: FontStyle.italic, height: 1.05);
    final task = ansiSans(
      size: 17,
      weight: FontWeight.w600,
      color: AnsiColors.surface,
      height: 1.25,
    );
    final then = ansiMono(size: 10, color: muted, letterSpacing: 0.8);
    final nx = ansiSans(
      size: 14.5,
      weight: FontWeight.w600,
      color: AnsiColors.surface,
    );
    final small = ansiSans(size: 12, color: muted);
    Widget next(String head, FeastJobs jobs) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text('$head ${formatClock(jobs.at)}', style: then),
        const SizedBox(height: 2),
        Text(
          feastJobsLine(jobs.tasks),
          key: const ValueKey('feast-now-next'),
          maxLines: whole ? null : 2,
          overflow: whole ? null : TextOverflow.ellipsis,
          style: nx,
        ),
      ],
    );

    final children = <Widget>[
      switch (card.kind) {
        FeastNowKind.doing => Text(
          feastJobsLine(card.jobs),
          key: const ValueKey('feast-now-big'),
          maxLines: whole ? null : 3,
          overflow: whole ? null : TextOverflow.ellipsis,
          style: task,
        ),
        FeastNowKind.over => Text(
          card.minutes == 0 ? 'Time’s up' : '${feastSpan(card.minutes)} over',
          key: const ValueKey('feast-now-big'),
          style: big,
        ),
        FeastNowKind.ahead => Text(
          '${feastSpan(card.minutes)} ahead',
          key: const ValueKey('feast-now-big'),
          style: big,
        ),
        FeastNowKind.free => Text(
          '${feastSpan(card.minutes)} free',
          key: const ValueKey('feast-now-big'),
          style: big,
        ),
        FeastNowKind.done => Text(
          'Nothing left to do',
          key: const ValueKey('feast-now-big'),
          style: big,
        ),
      },
      if (card.kind == FeastNowKind.doing) ...[
        const SizedBox(height: 3),
        Text('till ${formatClock(card.jobs.first.end)}', style: small),
      ],
      if (card.progress case final p?) _Bar(share: p),
      if (card.kind == FeastNowKind.over) ...[
        const SizedBox(height: 12),
        Text('STILL GOING?', style: then),
        const SizedBox(height: 2),
        Text(
          feastJobsLine(card.jobs),
          maxLines: whole ? null : 2,
          overflow: whole ? null : TextOverflow.ellipsis,
          style: nx,
        ),
      ],
      if (card.next case final n?)
        if (card.kind == FeastNowKind.ahead) ...[
          next('NEXT, DUE AT', n),
          if (n.at > now) ...[
            const SizedBox(height: 3),
            Text('Start it now if you like.', style: small),
          ],
        ] else
          next('THEN, AT', n),
      if (card.kind == FeastNowKind.ahead && card.jobs.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'Still going: ${feastJobsLine(card.jobs, midSentence: true)}, '
          'till ${formatClock(card.jobs.first.end)}',
          maxLines: whole ? null : 2,
          overflow: whole ? null : TextOverflow.ellipsis,
          style: small,
        ),
      ],
      if (card.kind == FeastNowKind.done) ...[
        const SizedBox(height: 12),
        Text('ON THE TABLE AT ${formatClock(serveAt)}', style: then),
      ],
    ];

    return Container(
      key: const ValueKey('feast-now'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: over ? AnsiColors.cautionInk : AnsiColors.herbDeep,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Kicker(left: 'NOW', right: formatClock(now), color: muted),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}

/// The soft card under the Now card on a wide screen: the job after next,
/// and the one after that.
class FeastAfterCard extends StatelessWidget {
  const FeastAfterCard({required this.after, this.then, super.key});

  final FeastJobs after;
  final FeastJobs? then;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('feast-after'),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: AnsiColors.paper,
      border: Border.all(color: AnsiColors.line),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Kicker(
          left: 'AFTER THAT',
          right: formatClock(after.at),
          color: AnsiColors.muted,
        ),
        const SizedBox(height: 6),
        Text(
          feastJobsLine(after.tasks),
          style: ansiSans(
            size: 17,
            weight: FontWeight.w600,
            color: AnsiColors.herbDeep,
            height: 1.25,
          ),
        ),
        if (then case final t?) ...[
          const SizedBox(height: 12),
          Text(
            'THEN, AT ${formatClock(t.at)}',
            style: ansiMono(
              size: 10,
              color: AnsiColors.muted,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            feastJobsLine(t.tasks),
            style: ansiSans(size: 14.5, weight: FontWeight.w600),
          ),
        ],
      ],
    ),
  );
}

/// *Nudge*: everything not yet started, five minutes later or earlier. It
/// never replans and needs no connection.
class FeastNudgeRow extends StatelessWidget {
  const FeastNudgeRow({
    required this.nudgedBy,
    required this.onNudge,
    super.key,
  });

  /// How far the nudges have moved the plan so far, in all.
  final int nudgedBy;
  final void Function(int minutes) onNudge;

  @override
  Widget build(BuildContext context) {
    final moved = nudgedBy == 0
        ? null
        : '${nudgedBy.abs()} min ${nudgedBy > 0 ? 'later' : 'earlier'}';
    final kicker = ansiMono(
      size: 10,
      color: AnsiColors.muted,
      letterSpacing: 1.4,
    );
    return Column(
      key: const ValueKey('feast-nudge'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('NUDGE', style: kicker),
            const SizedBox(width: 8),
            if (moved != null)
              Expanded(
                child: Text(
                  'moved $moved',
                  key: const ValueKey('feast-nudge-moved'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ansiSans(size: 12, color: AnsiColors.muted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: FButton(
                key: const ValueKey('feast-nudge-earlier'),
                size: FButtonSizeVariant.sm,
                variant: FButtonVariant.outline,
                onPress: () => onNudge(-kFeastNudgeStep),
                child: const Text('−$kFeastNudgeStep min'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FButton(
                key: const ValueKey('feast-nudge-later'),
                size: FButtonSizeVariant.sm,
                variant: FButtonVariant.outline,
                onPress: () => onNudge(kFeastNudgeStep),
                child: const Text('+$kFeastNudgeStep min'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker({required this.left, required this.right, required this.color});

  final String left;
  final String right;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = ansiMono(size: 10, color: color, letterSpacing: 1.4);
    return Row(
      children: [
        Expanded(child: Text(left, style: style)),
        Text(right, style: style),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.share});

  final double share;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(3),
      // The track takes the card's width and the fill is placed on it: a
      // bare fill in a Stack gets loose constraints and paints nothing.
      child: SizedBox(
        height: 5,
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: AnsiColors.surface.withValues(alpha: 0.18),
              ),
            ),
            Positioned.fill(
              child: FractionallySizedBox(
                key: const ValueKey('feast-now-bar'),
                alignment: Alignment.centerLeft,
                widthFactor: share.clamp(0.0, 1.0),
                child: const ColoredBox(color: _barFill),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
