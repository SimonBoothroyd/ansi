/// The home's settings and the people's usual portions, for `/account`.
///
/// [ThisHomeSettings] is the open home card's body: the week's span, the money
/// it is in, and its kitchen. [UsualPortions] is a `−`/`+` row per person
/// under *Every home*: a portion is the person's, read wherever demand is
/// counted (an entry's override is the exception). Either member may set
/// either's, and every change writes through.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/sync/sync_health.dart';
import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../core/units/portions.dart';
import '../../../core/week_shape.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_modals.dart';
import '../../../shared/ansi_stepper_row.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/inline_amount_field.dart';
import '../../../shared/write.dart';
import '../../account/data/household_providers.dart';
import '../../feast/presentation/feast_kitchen_form.dart';
import '../data/planning_providers.dart';
import '../domain/planning.dart';
import 'week_view_models.dart';
import 'week_widgets.dart';

/// The open home card's body: the week's span as two chips, then the money
/// and the kitchen as rows.
class ThisHomeSettings extends StatelessWidget {
  const ThisHomeSettings({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AnsiMicroLabel('Week', gap: 6),
      const WeekStartControl(),
      const SizedBox(height: 12),
      FItemGroup(
        children: [
          FItem(
            prefix: const Icon(FLucideIcons.banknote),
            title: const Text('Money in'),
            suffix: const CurrencyLine(),
          ),
          const HomeKitchenRow(),
        ],
      ),
    ],
  );
}

/// A row per member: their avatar and name, that they are away when they
/// live in another home, and their usual portion as `−  ×1  +`.
class UsualPortions extends ConsumerWidget {
  const UsualPortions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Live: the partner's write lands here too, mid-screen.
    final members = ref.watch(membersProvider).asData?.value ?? const [];
    if (members.isEmpty) return const SizedBox.shrink();
    final repo = ref.read(planningRepositoryProvider);
    return FItemGroup(
      children: [
        for (final (i, m) in members.indexed)
          FItem(
            key: ValueKey('portion-${m.id}'),
            prefix: EaterAvatar(member: m, color: memberColor(i)),
            title: Text(m.displayName, style: ansiSerif(size: AnsiType.row)),
            // Someone whose phone is in another of their homes is away, and
            // new meals leave them out until they move there.
            subtitle: m.isHere
                ? null
                // FItem ends a subtitle in `…`, which alone cuts it to one
                // line; the sentence wraps instead.
                : Text(
                    'away · not on new meals until they move here',
                    maxLines: 4,
                    style: ansiMono(size: 10.5, color: AnsiColors.muted),
                  ),
            suffix: PortionStepper(
              fieldKey: ValueKey('portion-field-${m.id}'),
              value: m.portionFactor,
              onChanged: (factor) => unawaited(
                ref.write(
                  context,
                  'set ${m.displayName}’s usual portion',
                  () => repo.setPortionFactor(m.id, factor),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// `−  ×¾  +`: a quarter at a time within ¼..3, and a tap on the number
/// makes it a field. A typed portion is read as an amount is (`3/4`, `¾`,
/// `0.75`, `1 1/2`) and kept as typed; anything it cannot read puts the old
/// value back. It saves on Done or when the field loses focus.
class PortionStepper extends HookWidget {
  const PortionStepper({
    required this.value,
    required this.onChanged,
    this.fieldKey,
    super.key,
  });

  final double value;
  final ValueChanged<double> onChanged;

  /// Keys the field while it is open, so a test can type into it.
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final typing = useState(false);
    final controller = useTextEditingController();
    final focus = useFocusNode();

    // The focus listener outlives a build, so it reads the latest of these.
    final latest = useRef((value: value, onChanged: onChanged))
      ..value = (value: value, onChanged: onChanged);
    void commit() {
      if (!typing.value) return;
      typing.value = false;
      final typed = readPortionFactor(controller.text);
      if (typed != null && (typed - latest.value.value).abs() > 1e-9) {
        latest.value.onChanged(typed);
      }
    }

    final commitRef = useRef(commit)..value = commit;
    useEffect(() {
      void lost() {
        if (!focus.hasFocus) commitRef.value();
      }

      focus.addListener(lost);
      return () => focus.removeListener(lost);
    }, [focus]);
    useEffect(() {
      if (typing.value) focus.requestFocus();
      return null;
    }, [typing.value]);

    final up = portionStepUp(value);
    final down = portionStepDown(value);
    return AnsiStepperRow(
      small: true,
      value: typing.value
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: InlineAmountField(
                fieldKey: fieldKey,
                controller: controller,
                focusNode: focus,
                fractions: true,
                width: kInlineAmountWidth,
                onSubmit: commit,
              ),
            )
          : AnsiTap(
              onTap: () {
                final text = formatFraction(value);
                controller.value = TextEditingValue(
                  text: text,
                  selection: TextSelection(
                    baseOffset: 0,
                    extentOffset: text.length,
                  ),
                );
                typing.value = true;
              },
              child: SizedBox(
                width: kInlineAmountWidth + 8,
                child: Text(
                  '×${formatFraction(value)}',
                  textAlign: TextAlign.center,
                  style: ansiMono(size: 13, weight: FontWeight.w600),
                ),
              ),
            ),
      onDecrement: down == null ? null : () => onChanged(down),
      onIncrement: up == null ? null : () => onChanged(up),
    );
  }
}

/// The home's currency, said, as the *Money in* row's value: `€ EUR`. Chosen
/// when the home was made and never changed here, because prices belong to
/// the home and a new code would only relabel them.
class CurrencyLine extends ConsumerWidget {
  const CurrencyLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(householdCurrencyProvider);
    final sign = c.symbol == c.code ? c.code : '${c.symbol} ${c.code}';
    return Text(
      sign,
      key: const ValueKey('household-currency'),
      style: ansiMono(size: 12, color: AnsiColors.muted),
    );
  }
}

/// The household's first day of the week: two chips naming each week's span,
/// a confirm, and a note line while there is something to report.
///
/// Online-only: the flip is one server transaction re-homing every planned
/// week, so offline the chips go inert with the reason. A failure shows as the
/// write door's toast (with Retry) and as an amber note until the next attempt.
class WeekStartControl extends HookConsumerWidget {
  const WeekStartControl({super.key});

  /// The two days offered; the code handles any start day.
  static const _offered = [DateTime.sunday, DateTime.monday];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shape = ref.watch(weekShapeProvider);
    final reachable = ref.watch(serverReachableProvider).value ?? true;
    final moving = useState(false);
    final failed = useState(false);
    final inert = moving.value || !reachable;

    Future<void> pick(int startsOn) async {
      if (inert || startsOn == shape.startsOn) return;
      final span = weekSpanLabel(WeekShape(startsOn));
      // Captured before the confirm: the dialog is an async gap, and the write
      // goes through these handles (`shared/write.dart`), never this `ref`.
      final container = ProviderScope.containerOf(context, listen: false);
      final host = hostContextOf(context);
      final repo = ref.read(householdRepositoryProvider);
      final yes = await askAnsi(
        context,
        title: 'Run weeks $span?',
        body: 'Your planned weeks will shift to match.',
        confirm: span,
      );
      if (!yes) return;
      moving.value = true;
      failed.value = false;
      final done = await container.writeOk(
        host,
        'move your weeks',
        () => repo.setWeekStart(startsOn),
      );
      // Only this row's display remains to update.
      if (!context.mounted) return;
      moving.value = false;
      failed.value = !done;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Opacity(
          opacity: inert ? 0.45 : 1,
          child: Row(
            children: [
              for (final day in _offered)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: AnsiChip(
                    label: weekSpanLabel(WeekShape(day)),
                    selected: shape.startsOn == day,
                    onTap: () => unawaited(pick(day)),
                  ),
                ),
            ],
          ),
        ),
        if (weekStartNote(
              moving: moving.value,
              reachable: reachable,
              failed: failed.value,
            )
            case final note?) ...[
          const SizedBox(height: 6),
          Text(
            note,
            style: ansiMono(
              size: 10.5,
              color: switch ((failed.value, reachable)) {
                (true, _) => AnsiColors.aging,
                (_, false) => AnsiColors.gone,
                _ => AnsiColors.muted,
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// `Sun – Sat`, `Mon – Sun`: the week's first and last day, so a chip names
/// the whole span whichever day it starts on.
String weekSpanLabel(WeekShape shape) =>
    '${shape.labelShort(0)} – ${shape.labelShort(6)}';

/// The note under the chips: running, failed or unavailable offline. Null
/// when there is nothing to say.
String? weekStartNote({
  required bool moving,
  required bool reachable,
  required bool failed,
}) {
  if (moving) return 'moving your weeks…';
  if (failed) return 'couldn’t move your weeks · try again';
  if (!reachable) return 'needs a connection';
  return null;
}
