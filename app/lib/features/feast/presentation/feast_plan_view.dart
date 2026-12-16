/// The plan, once it is saved: every job by its time and its cook.
///
/// A plain read-only list standing in for the timeline (frame A, the lanes
/// and the Now cards), which replaces this page when it is built.
library;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/guarded_navigation.dart';
import '../../planning/presentation/week_view_models.dart';
import '../domain/feast.dart';
import '../domain/feast_plan.dart';
import '../domain/feast_setup.dart';
import 'feast_view_models.dart';
import 'feast_week_row.dart';

class FeastPlanView extends ConsumerWidget {
  const FeastPlanView({required this.feastId, super.key});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = ref.watch(feastByIdProvider(feastId)).asData?.value;
    final record = ref.watch(feastPlanRecordProvider(feastId)).asData?.value;
    final past = feast != null && feast.day.isBefore(ref.watch(todayProvider));
    return FScaffold(
      childPad: false,
      header: FHeader.nested(
        title: Text(feast?.name ?? 'Feast', style: ansiHeaderTitle()),
        prefixes: [
          FHeaderAction.back(onPress: () => ansiBack(context, home: '/week')),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: switch ((feast, record)) {
          (null, _) => const SizedBox.shrink(),
          (final Feast f, final r?) when r.hasPlan => _PlanList(
            feast: f,
            plan: r.plan!,
            setup: r.setup,
            clashes: [
              for (final c in r.clashes ?? const <Map<String, Object?>>[])
                '${c['message']}',
            ],
          ),
          (final Feast _, _) => Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Column(
              children: [
                Text('No plan yet.', style: ansiSerif(size: AnsiType.heading)),
                const SizedBox(height: 14),
                if (!past)
                  FButton(
                    onPress: () =>
                        context.pushOnce(feastPlanningRoute(feastId)),
                    child: const Text('Plan the feast'),
                  ),
              ],
            ),
          ),
        },
      ),
    );
  }
}

class _PlanList extends StatelessWidget {
  const _PlanList({
    required this.feast,
    required this.plan,
    required this.setup,
    required this.clashes,
  });

  final Feast feast;
  final Map<String, Object?> plan;
  final Map<String, Object?>? setup;
  final List<String> clashes;

  @override
  Widget build(BuildContext context) {
    final FeastPlan read;
    try {
      read = FeastPlan.fromJson(plan);
    } on FormatException {
      return Text(
        'This plan can’t be read by this version of Ansi.',
        style: ansiSans(size: 14, color: AnsiColors.muted),
      );
    }
    final names = <String, String>{};
    final dishes = <String, String>{};
    try {
      final s = FeastSetup.fromJson(setup);
      for (final c in s.cooks) {
        names[c.id] = c.name;
      }
      for (final d in s.dishes) {
        dishes[d.id] = d.title;
      }
    } on Object {
      // A setup that does not read leaves the ids as they are.
    }
    final tasks = [...read.tasks]
      ..sort((a, b) {
        final byTime = a.start.compareTo(b.start);
        return byTime != 0 ? byTime : (a.cook ?? '').compareTo(b.cook ?? '');
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Eat at ${feastTimeLabel(feast.eatAt)}',
          style: ansiMono(size: 12, color: AnsiColors.muted),
        ),
        for (final c in clashes)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              c,
              style: ansiSans(size: 13, color: AnsiColors.cautionInk),
            ),
          ),
        const SizedBox(height: 12),
        for (final t in tasks)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    feastTimeLabel(t.start),
                    style: ansiMono(size: 12, weight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.label, style: ansiSans(size: 14.5)),
                      Text(
                        [
                          dishes[t.dish] ?? t.dish,
                          '${t.minutes} min',
                          if (t.cook != null) names[t.cook] ?? t.cook!,
                        ].join(' · '),
                        style: ansiMono(size: 10.5, color: AnsiColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
