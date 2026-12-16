/// The plan's page: the timeline you cook from.
///
/// On a wide screen (frame A) it fills the window: the app's rail steps
/// aside, *‹ Week* is the way back, the feast and the Timers sit on the
/// left, and a lane for each oven place, hob ring and cook the plan uses
/// runs down the rest. On a phone (frame C) it is one cook's lane, whoever
/// is signed in when they cook, with a switch to follow another cook's, the
/// kitchen's timers as thin bars beside it, and the next timer at the foot.
///
/// Read-only: it draws the saved plan against the clock. A plan kept with
/// its clashes shows them in amber; a plan the feast has moved on from
/// shows *plan again*.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/sync/session.dart';
import '../../../core/text/curl_quotes.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/words.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_callout.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_layout.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/dashed_border_box.dart';
import '../../../shared/guarded_navigation.dart';
import '../../account/data/household_providers.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../planning/presentation/week_widgets.dart';
import '../domain/feast.dart';
import '../domain/feast_clock.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_repository.dart';
import '../domain/feast_setup.dart';
import '../domain/feast_timeline.dart';
import '../domain/home_kitchen.dart';
import 'feast_dish_palette.dart';
import 'feast_planning_controller.dart';
import 'feast_timeline_lanes.dart';
import 'feast_timers_list.dart';
import 'feast_view_models.dart';
import 'feast_week_row.dart';

/// Where the timeline's back goes when nothing is under it.
const _home = '/week';

class FeastTimelineView extends ConsumerWidget {
  const FeastTimelineView({required this.feastId, super.key});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = ref.watch(feastByIdProvider(feastId)).asData?.value;
    final record = ref.watch(feastPlanRecordProvider(feastId)).asData?.value;
    if (feast == null) return const _Bare(title: 'Feast');
    if (record == null || !record.hasPlan) {
      return _Bare(
        title: feast.name,
        child: _NoPlan(
          feastId: feastId,
          past: feast.day.isBefore(ref.watch(todayProvider)),
        ),
      );
    }
    final read = _ReadPlan.of(record);
    if (read == null) {
      return _Bare(
        title: feast.name,
        child: Text(
          'This plan can’t be read by this version of Ansi.',
          style: ansiSans(size: 14, color: AnsiColors.muted),
        ),
      );
    }
    final past = feast.day.isBefore(ref.watch(todayProvider));
    final outOfDate =
        !past &&
        ref.watch(feastStandingProvider(feastId)) ==
            FeastStanding.changedElsewhere;
    final page = _Page(feast: feast, read: read, outOfDate: outOfDate);
    return AnsiLayout.of(context) == AnsiLayout.expanded
        ? _WideTimeline(page: page)
        : _PhoneTimeline(page: page);
  }
}

/// A saved plan read against the setup it was checked against, and the
/// clashes the cook chose to keep.
class _ReadPlan {
  const _ReadPlan({
    required this.timeline,
    required this.clashes,
    required this.clashTasks,
  });

  /// Null when the plan or its setup does not read.
  static _ReadPlan? of(FeastPlanRecord record) {
    final FeastTimeline timeline;
    try {
      timeline = FeastTimeline.of(
        FeastSetup.fromJson(record.setup),
        FeastPlan.fromJson(record.plan),
      );
    } on FormatException {
      return null;
    }
    final clashes = <String>[];
    final tasks = <String>{};
    for (final c in record.clashes ?? const <Map<String, Object?>>[]) {
      if (c['message'] case final String m) clashes.add(m);
      if (c['tasks'] case final List<Object?> ids) {
        tasks.addAll(ids.whereType<String>());
      }
    }
    return _ReadPlan(timeline: timeline, clashes: clashes, clashTasks: tasks);
  }

  final FeastTimeline timeline;

  /// The checker's sentences, as kept.
  final List<String> clashes;

  /// The tasks they name.
  final Set<String> clashTasks;
}

/// What both forms draw from.
class _Page {
  const _Page({
    required this.feast,
    required this.read,
    required this.outOfDate,
  });

  final Feast feast;
  final _ReadPlan read;

  /// The feast changed outside its form since this plan was made.
  final bool outOfDate;

  FeastTimeline get timeline => read.timeline;
}

/// *plan again*: planning from the recipes, those gone through before read
/// from the cache, as the Week row's mark does.
void _planAgain(BuildContext context, WidgetRef ref, String feastId) {
  ref.invalidate(feastPlanningControllerProvider(feastId));
  context.pushOnce(feastPlanningRoute(feastId));
}

class _PlanAgainMark extends ConsumerWidget {
  const _PlanAgainMark({required this.feastId});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AnsiTap(
    key: const ValueKey('feast-timeline-plan-again'),
    onTap: () => _planAgain(context, ref, feastId),
    radius: AnsiRadii.pill,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AnsiColors.caution,
        border: Border.all(color: AnsiColors.cautionLine),
        borderRadius: BorderRadius.circular(AnsiRadii.pill),
      ),
      child: Text(
        'plan again',
        style: ansiMono(size: 10.5, color: AnsiColors.cautionInk),
      ),
    ),
  );
}

/// The clashes a plan was kept with, one amber note each, every sentence in
/// full. The checker's straight quotes are curled here, for the eye only.
class _Clashes extends StatelessWidget {
  const _Clashes({required this.clashes});

  final List<String> clashes;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('feast-timeline-clashes'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in clashes.indexed) ...[
        if (i > 0) const SizedBox(height: 7),
        AnsiCallout(
          tone: AnsiTone.caution,
          icon: FLucideIcons.triangleAlert,
          body: curlQuotes(c),
        ),
      ],
    ],
  );
}

/// The phone's clashes, above the lane: one is said in full; more are a
/// count whose *See them* opens every one in a sheet. Never a box that cuts a
/// sentence off.
class _PhoneClashes extends StatelessWidget {
  const _PhoneClashes({required this.clashes});

  final List<String> clashes;

  @override
  Widget build(BuildContext context) {
    if (clashes.length == 1) return _Clashes(clashes: clashes);
    final n = clashes.length;
    return AnsiCallout(
      key: const ValueKey('feast-timeline-clash-count'),
      tone: AnsiTone.caution,
      icon: FLucideIcons.triangleAlert,
      body: '$n ${plural(n, 'thing')} still clash in this plan.',
      action: 'See them',
      onAction: () => unawaited(
        showAnsiSheet<void>(
          context: context,
          builder: (context) => AnsiSheetShell(
            title: 'What still clashes',
            centerTitle: false,
            dismiss: AnsiSheetDismiss.close,
            scrollable: true,
            children: [_Clashes(clashes: clashes)],
          ),
        ),
      ),
    );
  }
}

/// A cook's face: a member in their roster colour, anyone else a dashed
/// ring, each with their initial.
class _CookFace extends ConsumerWidget {
  const _CookFace({required this.cook, this.size = 22});

  final FeastCook cook;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roster = ref.watch(membersProvider).asData?.value ?? const [];
    final rank = roster.indexWhere((m) => m.id == cook.id);
    final name = cook.name.trim();
    final initial = name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
    final text = Text(
      initial,
      style: ansiMono(
        size: size * 0.45,
        weight: FontWeight.w600,
        color: rank < 0 ? AnsiColors.ink : AnsiColors.surface,
      ),
    );
    if (rank < 0) {
      return SizedBox(
        width: size,
        height: size,
        child: DashedBorderBox(
          color: AnsiColors.muted,
          radius: size / 2,
          padding: EdgeInsets.zero,
          child: Center(child: text),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: memberColor(rank),
        shape: BoxShape.circle,
      ),
      child: text,
    );
  }
}

/// The page with no timeline: a feast not planned yet, or a plan this
/// build cannot read.
class _Bare extends StatelessWidget {
  const _Bare({required this.title, this.child});

  final String title;
  final Widget? child;

  @override
  Widget build(BuildContext context) => FScaffold(
    childPad: false,
    header: FHeader.nested(
      title: Text(title, style: ansiHeaderTitle()),
      prefixes: [
        FHeaderAction.back(onPress: () => ansiBack(context, home: _home)),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 32),
      child: child ?? const SizedBox.shrink(),
    ),
  );
}

class _NoPlan extends StatelessWidget {
  const _NoPlan({required this.feastId, required this.past});

  final String feastId;
  final bool past;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('No plan yet.', style: ansiSerif(size: AnsiType.heading)),
      const SizedBox(height: 14),
      if (!past)
        FButton(
          onPress: () => context.pushOnce(feastPlanningRoute(feastId)),
          child: const Text('Plan the feast'),
        ),
    ],
  );
}

/// Scrolls the now line into view once, when the page first opens on the
/// feast's day; on any other day the timeline opens at its top.
void _useOpenOnNow(GlobalKey nowKey, {required bool today}) {
  useEffect(() {
    if (!today) return null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = nowKey.currentContext;
      if (at == null || !at.mounted) return;
      Scrollable.ensureVisible(at, alignment: 0.25);
    });
    return null;
  }, const []);
}

/// Frame A: full screen, the feast and its Timers on the left, the lanes on
/// the right.
class _WideTimeline extends HookConsumerWidget {
  const _WideTimeline({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = page.feast;
    final timeline = page.timeline;
    final now = useFeastMinute(
      ref,
      feast.day,
      every: const Duration(seconds: 30),
    );
    final nowKey = useMemoized(GlobalKey.new);
    _useOpenOnNow(nowKey, today: now != null);
    final shape = ref.watch(weekShapeProvider);
    final kitchen = ref.watch(homeKitchenProvider).asData?.value;
    final dishes = timeline.setup.dishes.length;
    final cooks = timeline.setup.cooks.length;
    final meta = ansiSans(size: 12.5, color: AnsiColors.muted);

    final side = ListView(
      key: const ValueKey('feast-timeline-side'),
      padding: const EdgeInsets.fromLTRB(22, 22, 20, 20),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AnsiTap(
            key: const ValueKey('feast-timeline-back'),
            onTap: () => ansiBack(context, home: _home),
            semanticsLabel: 'Back to the Week',
            radius: 6,
            padding: const EdgeInsets.fromLTRB(0, 4, 6, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  FLucideIcons.chevronLeft,
                  size: 15,
                  color: AnsiColors.herbDeep,
                ),
                const SizedBox(width: 4),
                Text(
                  'Week',
                  style: ansiSans(size: 12.5, color: AnsiColors.herbDeep),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${shape.labelFull(feast.dayOfWeek)} ${formatDayMonth(feast.day)}'
                  ' · ${feast.mealSlot.toLowerCase()}'
              .toUpperCase(),
          style: ansiMono(size: 10, color: AnsiColors.herb, letterSpacing: 1.6),
        ),
        const SizedBox(height: 5),
        Text(
          feast.name,
          style: ansiSerif(size: AnsiType.display, weight: FontWeight.w500),
        ),
        const SizedBox(height: 7),
        Text.rich(
          TextSpan(
            style: meta,
            children: [
              TextSpan(
                text:
                    '$dishes ${plural(dishes, 'dish', plural: 'dishes')}'
                    ' · $cooks ${plural(cooks, 'cook')} · eat at ',
              ),
              TextSpan(
                text: formatClock(timeline.serveAt),
                style: meta.copyWith(
                  color: AnsiColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (page.outOfDate) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _PlanAgainMark(feastId: feast.id),
          ),
        ],
        if (page.read.clashes.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Clashes(clashes: page.read.clashes),
        ],
        const SizedBox(height: 18),
        FeastDishKey(timeline: timeline),
        if (timeline.timers.isNotEmpty) ...[
          const SizedBox(height: 18),
          FeastTimersHeading(timeline: timeline, day: feast.day),
          const SizedBox(height: 2),
          FeastTimersList(timeline: timeline, day: feast.day),
        ],
      ],
    );

    return FScaffold(
      childPad: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 300,
            decoration: const BoxDecoration(
              color: AnsiColors.surface,
              border: Border(right: BorderSide(color: AnsiColors.line)),
            ),
            child: side,
          ),
          Expanded(
            child: ColoredBox(
              color: AnsiColors.paper,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FeastWideHeads(
                      timeline: timeline,
                      ovenNotes: _ovenNotes(timeline, kitchen),
                      faces: {
                        for (final c in timeline.cooks)
                          c.id: _CookFace(cook: c),
                      },
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        key: const ValueKey('feast-timeline-scroll'),
                        padding: const EdgeInsets.only(bottom: 14),
                        child: FeastWideCanvas(
                          key: const ValueKey('feast-timeline'),
                          timeline: timeline,
                          marks: FeastTimelineMarks(
                            now: now,
                            clashes: page.read.clashTasks,
                          ),
                          nowKey: nowKey,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What each oven holds, in the cook's words when the home's kitchen still
  /// matches the one the plan was made for, else its places.
  static Map<String, String> _ovenNotes(
    FeastTimeline timeline,
    HomeKitchen? kitchen,
  ) {
    final now = kitchen?.toSetup().ovens ?? const <FeastOven>[];
    return {
      for (final use in timeline.ovens)
        use.oven.id: () {
          final i = now.indexWhere((o) => o.id == use.oven.id);
          if (i >= 0 && now[i].shelves == use.oven.shelves) {
            final o = kitchen!.ovens[i];
            final shelves =
                '${o.shelves} ${plural(o.shelves, 'shelf', plural: 'shelves')}';
            return o.sheets == 1
                ? shelves
                : '$shelves, ${o.sheets} sheets each';
          }
          return '${use.oven.shelves} ${plural(use.oven.shelves, 'place')}';
        }(),
    };
  }
}

/// Frame C: one cook's lane, the switch to another's, and the next timer.
class _PhoneTimeline extends HookConsumerWidget {
  const _PhoneTimeline({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = page.feast;
    final timeline = page.timeline;
    final now = useFeastMinute(
      ref,
      feast.day,
      every: const Duration(seconds: 30),
    );
    final nowKey = useMemoized(GlobalKey.new);
    _useOpenOnNow(nowKey, today: now != null);
    final me = ref.watch(currentMemberIdProvider);
    final picked = useState<String?>(null);
    final cooks = timeline.cooks;
    final cookId = switch (picked.value) {
      final id? when cooks.any((c) => c.id == id) => id,
      _ when cooks.any((c) => c.id == me) => me,
      _ => cooks.isEmpty ? null : cooks.first.id,
    };

    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(feast.name, style: ansiHeaderTitle()),
        prefixes: [
          FHeaderAction.back(onPress: () => ansiBack(context, home: _home)),
        ],
        suffixes: [
          if (page.outOfDate) ...[
            _PlanAgainMark(feastId: feast.id),
            const SizedBox(width: 6),
          ],
          _ServingPill(serveAt: timeline.serveAt),
          const SizedBox(width: 4),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (cooks.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: Row(
                children: [
                  for (final (i, c) in cooks.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    AnsiChip(
                      key: ValueKey('feast-cook-${c.id}'),
                      label: c.name,
                      selected: c.id == cookId,
                      icon: _CookFace(cook: c, size: 18),
                      onTap: () => picked.value = c.id,
                    ),
                  ],
                ],
              ),
            ),
          if (page.read.clashes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: _PhoneClashes(clashes: page.read.clashes),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'COMING UP',
                  style: ansiMono(
                    size: 10,
                    color: AnsiColors.muted,
                    letterSpacing: 1.4,
                  ),
                ),
                const Spacer(),
                FeastRailHeads(timeline: timeline),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              key: const ValueKey('feast-timeline-scroll'),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: FeastPhoneCanvas(
                key: const ValueKey('feast-timeline'),
                timeline: timeline,
                cookId: cookId,
                marks: FeastTimelineMarks(
                  now: now,
                  clashes: page.read.clashTasks,
                ),
                nowKey: nowKey,
              ),
            ),
          ),
          _PhoneFoot(timeline: timeline, day: feast.day),
        ],
      ),
    );
  }
}

class _ServingPill extends StatelessWidget {
  const _ServingPill({required this.serveAt});

  final int serveAt;

  static const _fill = Color(0xFFFBF1DA);
  static const _ink = Color(0xFF6E4A00);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: _fill,
      borderRadius: BorderRadius.circular(AnsiRadii.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(FLucideIcons.utensils, size: 11, color: _ink),
        const SizedBox(width: 4),
        Text(
          formatClock(serveAt),
          style: ansiMono(size: 10.5, weight: FontWeight.w500, color: _ink),
        ),
      ],
    ),
  );
}

/// The phone's foot: the next timer to go off, or when the first pan goes
/// on. It opens the Timers.
class _PhoneFoot extends HookConsumerWidget {
  const _PhoneFoot({required this.timeline, required this.day});

  final FeastTimeline timeline;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = useFeastClock(ref, day, every: const Duration(seconds: 1));
    final now = at == null ? null : at.hour * 60 + at.minute;
    final running = now == null ? const <FeastTask>[] : timeline.runningAt(now);
    final heat = timeline.firstHeat;
    final coming = timeline.comingAfter(now);
    final muted = ansiSans(size: 12.5, color: AnsiColors.muted);

    final Widget line;
    if (running.isNotEmpty) {
      final t = running.first;
      line = Row(
        children: [
          _marker(t),
          const SizedBox(width: 9),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: ansiSans(size: 12.5),
                children: [
                  TextSpan(
                    text: t.label,
                    style: ansiSans(size: 12.5, weight: FontWeight.w600),
                  ),
                  TextSpan(text: ' · till ${formatClock(t.end)}', style: muted),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 9),
          Text(
            feastTimeLeft(at!, t),
            key: const ValueKey('feast-timeline-foot-left'),
            style: ansiMono(size: 14, weight: FontWeight.w500),
          ),
          if (running.length > 1) ...[
            const SizedBox(width: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AnsiColors.herbSoft,
                borderRadius: BorderRadius.circular(AnsiRadii.pill),
              ),
              child: Text(
                '+${running.length - 1}',
                style: ansiMono(size: 10.5, color: AnsiColors.herbDeep),
              ),
            ),
          ],
        ],
      );
    } else if (heat != null && (now == null || now < heat)) {
      line = Text(
        'Nothing cooking yet. First pan on at ${formatClock(heat)}.',
        style: muted,
      );
    } else if (coming.isNotEmpty) {
      final t = coming.first;
      line = Row(
        children: [
          _marker(t),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              t.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ansiSans(size: 12.5, weight: FontWeight.w600),
            ),
          ),
          Text(formatClock(t.start), style: ansiMono(size: 12)),
        ],
      );
    } else {
      return const SizedBox.shrink();
    }

    final foot = Container(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AnsiColors.line)),
      ),
      child: line,
    );
    if (timeline.timers.isEmpty) return foot;
    return FTappable(
      key: const ValueKey('feast-timeline-foot'),
      semanticsLabel: 'Timers',
      onPress: () => unawaited(
        showFeastTimersSheet(context, timeline: timeline, day: day),
      ),
      child: foot,
    );
  }

  Widget _marker(FeastTask t) => t.station == null
      ? Icon(
          FLucideIcons.hourglass,
          size: 12,
          color: feastHueOf(timeline.lookOf(t.dish)).onTint,
        )
      : FeastDishDot(look: timeline.lookOf(t.dish), size: 9);
}
