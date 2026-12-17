/// A feast on the Week: one row under its slot, like any meal. The title,
/// with a small amber utensils icon, opens the plan or the planning; the
/// avatars open the feast's form; `−` takes it off with the undo toast,
/// except while Claude is planning it.
/// Where a meal row puts its cook marker: *planning* in grey while the
/// server plans it, *a question* in amber while Claude waits on a cook,
/// *plan again* in amber only when the feast was changed outside its form,
/// and *not planned* in grey while it has no plan yet, made or copied.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_sheet_shell.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/ansi_toast.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/write.dart';
import '../../account/data/household_providers.dart';
import '../../planning/domain/planning.dart';
import '../../planning/presentation/week_view_models.dart';
import '../../planning/presentation/week_widgets.dart';
import '../data/feast_providers.dart';
import '../domain/feast.dart';
import 'feast_form_sheet.dart';
import 'feast_planning_controller.dart';
import 'feast_planning_view.dart' show FeastServerStrip;
import 'feast_view_models.dart';

/// The plan's page: the timeline.
String feastPlanRoute(String feastId) => '/feasts/$feastId';

/// The planning screen.
String feastPlanningRoute(String feastId) => '/feasts/$feastId/planning';

/// Where a feast's title goes, and with what intent: its plan once there
/// is one (always, for a day gone by); the planning screen to plan it when
/// there is none; and the planning screen only to read while the server is
/// planning it or this device does not know yet.
({String location, FeastPlanIntent? intent}) feastTitleRoute({
  required String feastId,
  required FeastStanding? standing,
  required bool past,
}) {
  if (past) return (location: feastPlanRoute(feastId), intent: null);
  return switch (standing) {
    FeastStanding.unplanned => (
      location: feastPlanningRoute(feastId),
      intent: FeastPlanIntent.plan,
    ),
    FeastStanding.planning || FeastStanding.asking || null => (
      location: feastPlanningRoute(feastId),
      intent: FeastPlanIntent.show,
    ),
    _ => (location: feastPlanRoute(feastId), intent: null),
  };
}

/// Opens [feastId]'s planning with [intent]: only a *Plan* tap starts.
void openFeastPlanning(
  BuildContext context,
  String feastId,
  FeastPlanIntent intent,
) => context.pushOnce(feastPlanningRoute(feastId), extra: intent);

/// The phone Week's row for [feastId]; [wide] lays it out as the day pane's
/// meals are, with [slot] over it.
class FeastWeekRow extends ConsumerWidget {
  const FeastWeekRow({
    required this.feastId,
    required this.roster,
    this.dimmed = false,
    this.wide = false,
    this.slot,
    super.key,
  });

  final String feastId;
  final List<Member> roster;
  final bool dimmed;
  final bool wide;

  /// The slot label, in the wide pane, on the first meal of its slot.
  final String? slot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feast = ref.watch(feastByIdProvider(feastId)).asData?.value;
    if (feast == null) return const SizedBox.shrink();
    final standing = ref.watch(feastStandingProvider(feastId));
    final past = feast.day.isBefore(ref.watch(todayProvider));
    final mark = !past && standing == FeastStanding.changedElsewhere;
    final route = feastTitleRoute(
      feastId: feastId,
      standing: standing,
      past: past,
    );

    final title = AnsiTap(
      key: ValueKey('feast-title-$feastId'),
      onTap: () => context.pushOnce(route.location, extra: route.intent),
      radius: 4,
      padding: EdgeInsets.symmetric(vertical: wide ? 4 : 10),
      child: Row(
        children: [
          const Icon(FLucideIcons.utensils, size: 14, color: AnsiColors.aging),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              feast.name,
              overflow: wide ? null : TextOverflow.ellipsis,
              style: wide
                  ? ansiSerif(size: AnsiType.row, weight: FontWeight.w500)
                  : ansiSans(
                      size: 15,
                      color: AnsiColors.herbDeep,
                      weight: FontWeight.w600,
                    ),
            ),
          ),
        ],
      ),
    );
    final avatars = AnsiTap(
      key: ValueKey('feast-eaters-$feastId'),
      onTap: () => showFeastFormSheet(context, feast: feast),
      semanticsLabel: 'Edit the feast',
      padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
      child: EaterAvatarStack(roster: roster, eaterIds: feast.eaterIds.toSet()),
    );
    final remove = AnsiTap(
      key: ValueKey('feast-remove-$feastId'),
      onTap: () => unawaited(removeFeastDoor(context, ref, feast)),
      semanticsLabel: 'Remove the feast',
      color: AnsiColors.muted,
      padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
      child: const Icon(FLucideIcons.minus, size: 16),
    );
    Widget word(String key, String text, Color color) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnsiTap(
          key: ValueKey('$key-$feastId'),
          onTap: () => context.pushOnce(route.location, extra: route.intent),
          radius: 4,
          child: Text(text, style: ansiMono(size: 10.5, color: color)),
        ),
      ),
    );
    final notPlanned = past
        ? null
        : switch (standing) {
            FeastStanding.unplanned => word(
              'feast-not-planned',
              'not planned',
              AnsiColors.muted,
            ),
            FeastStanding.planning => word(
              'feast-planning',
              'planning',
              AnsiColors.muted,
            ),
            FeastStanding.asking => word(
              'feast-a-question',
              'a question',
              AnsiColors.cautionInk,
            ),
            _ => null,
          };
    final again = mark
        ? Padding(
            padding: const EdgeInsets.only(bottom: 6),
            // Under the title, not centred in the wide pane's stretched
            // column.
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnsiTap(
                key: ValueKey('feast-plan-again-$feastId'),
                onTap: () => _planAgain(context, ref),
                radius: 4,
                child: Text(
                  'plan again',
                  style: ansiMono(size: 10.5, color: AnsiColors.cautionInk),
                ),
              ),
            ),
          )
        : null;

    final body = wide
        ? Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.only(top: 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AnsiColors.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (slot != null)
                      Text(
                        slot!.toUpperCase(),
                        style: ansiMono(
                          size: 9.5,
                          color: AnsiColors.muted,
                          weight: FontWeight.w500,
                          letterSpacing: 1.5,
                        ),
                      ),
                    const Spacer(),
                    avatars,
                    remove,
                  ],
                ),
                Align(alignment: Alignment.centerLeft, child: title),
                ?again,
                ?notPlanned,
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: title),
                  avatars,
                  remove,
                ],
              ),
              ?again,
              ?notPlanned,
            ],
          );
    return Opacity(opacity: dimmed ? 0.38 : 1, child: body);
  }

  /// *plan again*: planning from the recipes, those gone through before
  /// read from the cache.
  void _planAgain(BuildContext context, WidgetRef ref) =>
      openFeastPlanning(context, feastId, FeastPlanIntent.planAgain);
}

/// The `−` and the form's *Remove*: while Claude is planning the feast it
/// is not taken off; a sheet says why, with *Stop planning*.
Future<void> removeFeastDoor(
  BuildContext context,
  WidgetRef ref,
  Feast feast,
) async {
  final going = ref.read(feastRunBadgeProvider(feast.id)).asData?.value;
  if (going != null && going.going) {
    await showFeastPlanningRefusal(
      context,
      feastId: feast.id,
      text:
          'Claude is planning ${feast.name}. Stop planning to take it off '
          'the Week.',
    );
    return;
  }
  await removeFeastWithUndo(context, ref, feast);
}

/// The sheet a door shows while Claude is planning a feast: why it won't,
/// *Stop planning* (with its sending and couldn't-send states) and *Not
/// now*. Nothing is changed by the sheet itself.
Future<void> showFeastPlanningRefusal(
  BuildContext context, {
  required String feastId,
  required String text,
}) => showAnsiSheet<void>(
  context: context,
  builder: (sheet) => AnsiSheetShell(
    centerTitle: false,
    children: [FeastPlanningRefusal(feastId: feastId, text: text)],
  ),
);

/// The body of [showFeastPlanningRefusal]: it reads the server for as long
/// as it shows, and closes once planning has stopped.
class FeastPlanningRefusal extends HookConsumerWidget {
  const FeastPlanningRefusal({
    required this.feastId,
    required this.text,
    super.key,
  });

  final String feastId;
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = feastPlanningControllerProvider(feastId);
    final screen = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    useEffect(() {
      unawaited(controller.open());
      return null;
    }, const []);
    final going = feastPlanningGoing(screen.state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeastServerStrip(screen.strip),
        const SizedBox(height: 8),
        Text(
          going ?? true ? text : 'Planning has stopped. You can change it now.',
          style: ansiSans(size: 15),
        ),
        const SizedBox(height: 16),
        if (going ?? true)
          FeastStopButton(feastId: feastId)
        else
          FButton(
            onPress: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        if (going ?? true)
          FButton(
            key: const ValueKey('feast-not-now'),
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(context).pop(),
            child: const Text('Not now'),
          ),
      ],
    );
  }
}

/// Whether [state] says a run is going; null while it does not know yet.
bool? feastPlanningGoing(FeastPlanningState state) => switch (state) {
  FeastPlanningRecipes() || FeastPlanningTimings() => true,
  FeastPlanningOpening() ||
  FeastPlanningUnreachable() ||
  FeastPlanningCatchingUp() => null,
  _ => false,
};

/// *Stop planning*, sent from a door: *Sending…* while it is with the
/// server, *Couldn't send* when it failed. Off while offline.
class FeastStopButton extends ConsumerWidget {
  const FeastStopButton({required this.feastId, super.key});

  final String feastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = feastPlanningControllerProvider(feastId);
    final screen = ref.watch(provider);
    final send = screen.send;
    final going = feastPlanningGoing(screen.state) ?? false;
    return FButton(
      key: const ValueKey('feast-door-stop'),
      onPress: going && screen.canSend
          ? () => unawaited(ref.read(provider.notifier).stop())
          : null,
      child: Text(switch (send) {
        FeastSend(kind: FeastReplyKind.stop, sending: true) => 'Sending…',
        FeastSend(kind: FeastReplyKind.stop, sending: false) =>
          'Couldn’t send. Try again.',
        _ => 'Stop planning',
      }),
    );
  }
}

/// Takes [feast] and its dishes off the Week, with the Week's undo toast.
Future<void> removeFeastWithUndo(
  BuildContext context,
  WidgetRef ref,
  Feast feast,
) async {
  final repo = ref.read(feastRepositoryProvider);
  // Captured before the write: the undo fires from a toast after this row
  // is gone (`shared/write.dart`).
  final container = ProviderScope.containerOf(context, listen: false);
  final host = hostContextOf(context);
  final day = ref.read(weekShapeProvider).labelFull(feast.dayOfWeek);
  final removed = await container.write(
    host,
    'remove the feast',
    () => repo.removeFeast(feast.id),
  );
  if (removed == null) return;
  showAnsiUndoToast(
    // The host outlives the row, and the row is the one just removed.
    // ignore: use_build_context_synchronously
    host.context,
    what: 'Removed ${feast.name} from $day.',
    detail: '${feast.mealSlot.toLowerCase()} · ${feast.dishes.length} dishes',
    onUndo: () => unawaited(
      container.write(
        host,
        'put the feast back',
        () => repo.restoreFeast(removed),
      ),
    ),
  );
}
