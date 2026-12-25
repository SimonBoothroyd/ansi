/// The kitchen's one Now card, and the soft *After that* card under it on a
/// wide screen: what the plan's page says on the feast's day.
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
import '../domain/feast_now.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_steps.dart';
import 'feast_hands.dart';
import 'feast_steps_list.dart' show feastStepLength;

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

/// The Now card: what to put in or take out, with the button that says it is
/// done; else what the kitchen is doing, or how long is free. Then what is
/// next.
class FeastNowCardView extends StatelessWidget {
  const FeastNowCardView({
    required this.card,
    required this.now,
    required this.serveAt,
    this.place,
    this.hands,
    this.whole = false,
    super.key,
  });

  final FeastNowCard card;

  /// Minutes since the feast day's midnight.
  final int now;
  final int serveAt;

  /// Where [FeastNowCard.act] goes, in the kitchen's words.
  final String? place;

  /// What its buttons do; null draws none.
  final FeastHands? hands;

  /// Says its jobs in full, however long. The phone's card keeps them short:
  /// it is fixed over the steps, which say them whole.
  final bool whole;

  /// Whether [step] is a timer that has run, rather than something to start.
  bool _isTimeUp(FeastStep step) =>
      step.kind == FeastStepKind.takeOut ||
      (hands?.day.live.isStarted(step.task.id) ?? false);

  /// Where it goes and for how long, or how long it has been ready.
  String _about(FeastStep step) {
    if (_isTimeUp(step)) {
      return card.minutes == 0
          ? 'time’s up'
          : 'time’s up, ${card.minutes} min ago';
    }
    final t = step.task;
    return [
      ?place,
      if (t.minutes > 0)
        switch (t.station) {
          OvenStation(:final tempC) =>
            '${feastStepLength(t.minutes)} at $tempC°C',
          _ => feastStepLength(t.minutes),
        },
    ].join(' · ');
  }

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
          feastJobsLine(jobs.steps),
          key: const ValueKey('feast-now-next'),
          maxLines: whole ? null : 2,
          overflow: whole ? null : TextOverflow.ellipsis,
          style: nx,
        ),
      ],
    );

    final children = <Widget>[
      switch (card.kind) {
        FeastNowKind.act => Text(
          card.act!.said,
          key: const ValueKey('feast-now-big'),
          style: task,
        ),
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
      if (card.act case final step?) ...[
        if (_about(step) case final about when about.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(about, style: small),
        ],
        if (hands case final hands?) ...[
          const SizedBox(height: 11),
          _ActButtons(step: step, timeUp: _isTimeUp(step), hands: hands),
        ],
      ],
      if (card.kind == FeastNowKind.doing) ...[
        const SizedBox(height: 3),
        Text('till ${formatClock(card.jobs.first.task.end)}', style: small),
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
          next(n.at < now ? 'THEN, DUE AT' : 'THEN, AT', n),
      if (card.kind == FeastNowKind.ahead && card.jobs.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'Still going: ${feastJobsLine(card.jobs, midSentence: true)}, '
          'till ${formatClock(card.jobs.first.task.end)}',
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

/// The one or two buttons on the Now card, big enough for a floury thumb.
class _ActButtons extends StatelessWidget {
  const _ActButtons({
    required this.step,
    required this.timeUp,
    required this.hands,
  });

  final FeastStep step;
  final bool timeUp;
  final FeastHands hands;

  @override
  Widget build(BuildContext context) {
    Widget button(
      String label, {
      required Key key,
      required VoidCallback onPress,
      required bool filled,
    }) => FTappable(
      key: key,
      semanticsLabel: label,
      onPress: onPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? AnsiColors.surface : null,
          border: Border.all(color: filled ? AnsiColors.surface : _onDeepMuted),
          borderRadius: BorderRadius.circular(AnsiRadii.card),
        ),
        child: Text(
          label,
          style: ansiSans(
            size: 16,
            weight: FontWeight.w600,
            color: filled ? AnsiColors.herbDeep : AnsiColors.surface,
          ),
        ),
      ),
    );

    return Row(
      children: [
        if (timeUp) ...[
          Expanded(
            child: button(
              '+$kFeastMoreMinutes min',
              key: const ValueKey('feast-now-more'),
              onPress: () => hands.more(step),
              filled: false,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          flex: 2,
          child: button(
            timeUp && step.starts ? 'Done' : step.does,
            key: const ValueKey('feast-now-do'),
            onPress: () => hands.act(step),
            filled: true,
          ),
        ),
      ],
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
          feastJobsLine(after.steps),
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
            feastJobsLine(t.steps),
            style: ansiSans(size: 14.5, weight: FontWeight.w600),
          ),
        ],
      ],
    ),
  );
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
