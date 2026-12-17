/// What's in this home's kitchen: a card per oven and the hob rings, every
/// count a `−`/`+` row. On its own page, Account → the home card → *Kitchen*
/// (`/account/kitchen`), and once, the first time a feast is planned here, in
/// a sheet. The same editor in both, so the kitchen is set one way, wherever
/// it is met.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_back.dart';
import '../../../shared/ansi_callout.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_more_trigger.dart';
import '../../../shared/ansi_stepper_row.dart';
import '../../../shared/guarded_navigation.dart';
import '../../../shared/tour_anchor.dart';
import '../../../shared/write.dart';
import '../data/feast_providers.dart';
import '../domain/feast_run.dart' show FeastPlanIntent;
import '../domain/home_kitchen.dart';
import 'feast_view_models.dart';
import 'feast_week_row.dart' show openFeastPlanning;

/// The page the home card's *Kitchen* row opens.
const kHomeKitchenRoute = '/account/kitchen';

/// The kitchen as oven cards and ring rows. Every tap is a whole new
/// [HomeKitchen] for [onChanged].
class HomeKitchenEditor extends StatelessWidget {
  const HomeKitchenEditor({
    required this.kitchen,
    required this.onChanged,
    super.key,
  });

  final HomeKitchen kitchen;
  final ValueChanged<HomeKitchen> onChanged;

  @override
  Widget build(BuildContext context) {
    final ovens = kitchen.ovens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AnsiMicroLabel('Ovens', color: AnsiColors.herb),
        for (final (i, oven) in ovens.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _OvenCard(
              key: ValueKey('kitchen-oven-$i'),
              index: i,
              oven: oven,
              onChanged: (o) =>
                  onChanged(kitchen.copyWith(ovens: [...ovens]..[i] = o)),
              onRemove: ovens.length > 1
                  ? () => onChanged(kitchen.withoutOven(i))
                  : null,
            ),
          ),
        if (ovens.length < kMaxOvens)
          Align(
            alignment: Alignment.centerLeft,
            child: AnsiChip(
              key: const ValueKey('kitchen-add-oven'),
              label: 'Add an oven',
              icon: const Icon(FLucideIcons.plus, size: 14),
              selected: false,
              onTap: () => onChanged(kitchen.withOvens(ovens.length + 1)),
            ),
          ),
        const SizedBox(height: 22),
        const AnsiMicroLabel('Hob rings', color: AnsiColors.herb),
        _KitchenCard(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FItemGroup(
              children: [
                _countItem(
                  key: const ValueKey('kitchen-small'),
                  label: 'Small',
                  value: kitchen.small,
                  min: 0,
                  max: kMaxRings,
                  onChanged: (n) => onChanged(kitchen.copyWith(small: n)),
                ),
                _countItem(
                  key: const ValueKey('kitchen-medium'),
                  label: 'Medium',
                  value: kitchen.medium,
                  min: 0,
                  max: kMaxRings,
                  onChanged: (n) => onChanged(kitchen.copyWith(medium: n)),
                ),
                _countItem(
                  key: const ValueKey('kitchen-large'),
                  label: 'Large',
                  value: kitchen.large,
                  min: 0,
                  max: kMaxRings,
                  onChanged: (n) => onChanged(kitchen.copyWith(large: n)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The bordered card the ovens and the hob rings each sit in, so their counts
/// line up down the page.
class _KitchenCard extends StatelessWidget {
  const _KitchenCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AnsiColors.surface,
      border: Border.all(color: AnsiColors.line),
      borderRadius: BorderRadius.circular(AnsiRadii.card),
    ),
    child: child,
  );
}

/// One oven: its name and what it holds, its two counts, and, while there is
/// another oven, *Remove this oven* behind its `⋯`.
class _OvenCard extends StatelessWidget {
  const _OvenCard({
    required this.index,
    required this.oven,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final int index;
  final HomeOven oven;
  final ValueChanged<HomeOven> onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final onRemove = this.onRemove;
    return _KitchenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                const Icon(
                  FLucideIcons.chefHat,
                  size: 16,
                  color: AnsiColors.herb,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Oven ${index + 1}',
                        style: ansiSerif(size: AnsiType.row),
                      ),
                      Text(
                        ovenLine(oven),
                        style: ansiMono(size: 10.5, color: AnsiColors.muted),
                      ),
                    ],
                  ),
                ),
                if (onRemove != null)
                  FPopoverMenu(
                    menuBuilder: (_, controller, _) => [
                      FItemGroup(
                        children: [
                          FItem(
                            prefix: const Icon(FLucideIcons.trash2),
                            title: const Text('Remove this oven'),
                            onPress: () {
                              unawaited(controller.hide());
                              onRemove();
                            },
                          ),
                        ],
                      ),
                    ],
                    builder: (context, controller, _) => AnsiMoreTrigger(
                      key: ValueKey('kitchen-oven-$index-more'),
                      compact: true,
                      onTap: controller.toggle,
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 1, color: AnsiColors.line),
          Padding(
            padding: const EdgeInsets.all(8),
            child: FItemGroup(
              children: [
                _countItem(
                  key: ValueKey('kitchen-shelves-$index'),
                  label: 'Shelves',
                  value: oven.shelves,
                  min: 1,
                  max: kMaxShelves,
                  onChanged: (n) => onChanged(oven.copyWith(shelves: n)),
                ),
                _countItem(
                  key: ValueKey('kitchen-sheets-$index'),
                  label: 'Baking sheets on a shelf',
                  value: oven.sheets,
                  min: 1,
                  max: kMaxSheets,
                  onChanged: (n) => onChanged(oven.copyWith(sheets: n)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `3 shelves · 2 sheets each`: what an oven holds, under its name.
String ovenLine(HomeOven oven) {
  final shelves = '${oven.shelves} ${oven.shelves == 1 ? 'shelf' : 'shelves'}';
  final sheets = '${oven.sheets} ${oven.sheets == 1 ? 'sheet' : 'sheets'}';
  return '$shelves · $sheets each';
}

/// A count as a row: its name, then `−  n  +`, a step of one within
/// [min]..[max].
FItem _countItem({
  required Key key,
  required String label,
  required int value,
  required int min,
  required int max,
  required ValueChanged<int> onChanged,
}) => FItem(
  key: key,
  title: Text(label, style: ansiSans(size: 14)),
  suffix: AnsiStepperRow(
    small: true,
    value: SizedBox(
      width: 30,
      child: Text(
        '$value',
        textAlign: TextAlign.center,
        style: ansiMono(size: 13, weight: FontWeight.w600),
      ),
    ),
    onDecrement: value > min ? () => onChanged(value - 1) : null,
    onIncrement: value < max ? () => onChanged(value + 1) : null,
  ),
);

/// The home card's *Kitchen* row: what the kitchen holds, or that it is not
/// set yet, and the way to its page. It is the tour's `account.kitchen`: the
/// open home card draws it in every state, offline too.
class HomeKitchenRow extends ConsumerWidget with FItemMixin {
  const HomeKitchenRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kitchen = ref.watch(homeKitchenProvider).asData?.value;
    return TourAnchor(id: 'account.kitchen', child: _row(context, kitchen));
  }

  Widget _row(BuildContext context, HomeKitchen? kitchen) {
    return FItem(
      key: const ValueKey('kitchen-row'),
      prefix: const Icon(FLucideIcons.chefHat),
      title: const Text('Kitchen'),
      subtitle: Text(
        kitchen?.describe() ?? 'not set yet',
        style: ansiMono(size: 11, color: AnsiColors.muted),
      ),
      suffix: const Icon(FLucideIcons.chevronRight),
      onPress: () => context.pushOnce(kHomeKitchenRoute),
    );
  }
}

/// `/account/kitchen`: the home's kitchen, saving as you tap. Before it is
/// set it opens on [HomeKitchen.firstGuess], and the first tap saves it.
class HomeKitchenView extends ConsumerWidget {
  const HomeKitchenView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stored = ref.watch(homeKitchenProvider);
    final home = ref.watch(homeNameProvider).asData?.value;
    final kitchen = stored.asData?.value;
    void save(HomeKitchen next) {
      final repo = ref.read(homeKitchenRepositoryProvider);
      unawaited(
        ref.write(context, 'save the kitchen', () => repo.setKitchen(next)),
      );
    }

    final place = home ?? 'This home';
    // A hint from what has synced: while a feast of this home is being
    // planned, the kitchen it plans with waits. The server refuses the
    // change anyway.
    final planning = ref.watch(feastPlanningAnywhereProvider).asData?.value;
    return FScaffold(
      header: FHeader.nested(
        title: Text('Kitchen', style: ansiHeaderTitle()),
        prefixes: [FHeaderAction.back(onPress: () => ansiBack(context))],
      ),
      child: !stored.hasValue
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Text(
                  kitchen == null
                      ? '$place · not set yet · a first guess below · '
                            'any − or + sets it'
                      : '$place · for planning a feast here',
                  style: ansiMono(size: 10.5, color: AnsiColors.muted),
                ),
                if (planning != null) ...[
                  const SizedBox(height: 12),
                  AnsiCallout(
                    key: const ValueKey('kitchen-locked'),
                    tone: AnsiTone.caution,
                    icon: FLucideIcons.lock,
                    body:
                        '${planning.name} is being planned with this '
                        'kitchen. Change it once planning has finished.',
                    action: 'Open planning',
                    onAction: () => openFeastPlanning(
                      context,
                      planning.feastId,
                      FeastPlanIntent.show,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                IgnorePointer(
                  ignoring: planning != null,
                  child: Opacity(
                    opacity: planning != null ? 0.45 : 1,
                    child: HomeKitchenEditor(
                      kitchen: kitchen ?? HomeKitchen.firstGuess,
                      onChanged: save,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// The kitchen asked for the first time, inside planning: Later or Save.
/// Resolves to the kitchen saved, or null for Later.
class FirstKitchenSheet extends HookConsumerWidget {
  const FirstKitchenSheet({
    required this.onLater,
    required this.onSave,
    super.key,
  });

  final VoidCallback onLater;
  final ValueChanged<HomeKitchen> onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kitchen = useState(HomeKitchen.firstGuess);
    final home = ref.watch(homeNameProvider).asData?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (home != null)
          Text(
            home.toUpperCase(),
            style: ansiMono(
              size: 10,
              color: AnsiColors.muted,
              letterSpacing: 1.5,
            ),
          ),
        const SizedBox(height: 4),
        Text(
          'What’s in your kitchen?',
          style: ansiSerif(size: AnsiType.heading),
        ),
        const SizedBox(height: 6),
        Text(
          'You only do this once. It’s kept for ${home ?? 'this home'}, and '
          'you can change it in Account.',
          style: ansiSans(size: 13, color: AnsiColors.muted),
        ),
        const SizedBox(height: 16),
        HomeKitchenEditor(
          kitchen: kitchen.value,
          onChanged: (k) => kitchen.value = k,
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: FButton(
                variant: FButtonVariant.outline,
                onPress: onLater,
                child: const Text('Later'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FButton(
                onPress: () => onSave(kitchen.value),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
