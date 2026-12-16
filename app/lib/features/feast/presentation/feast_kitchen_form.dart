/// What's in this home's kitchen, as chips: on Account under Money in, and
/// once, the first time a feast is planned here, as a sheet. The same chips
/// in both, so the kitchen is set once, wherever it is met.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/ansi_chip.dart';
import '../../../shared/ansi_micro_label.dart';
import '../../../shared/ansi_tap.dart';
import '../../../shared/write.dart';
import '../data/feast_providers.dart';
import '../domain/home_kitchen.dart';
import 'feast_view_models.dart';

/// The kitchen's chips. Every tap is a whole new [HomeKitchen] for
/// [onChanged].
class HomeKitchenChips extends StatelessWidget {
  const HomeKitchenChips({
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
        _CountRow(
          key: const ValueKey('kitchen-ovens'),
          label: 'Ovens',
          value: ovens.length,
          picks: const [1, 2],
          min: 1,
          max: 4,
          onChanged: (n) => onChanged(kitchen.withOvens(n)),
        ),
        for (final (i, oven) in ovens.indexed) ...[
          if (ovens.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Text(
                'Oven ${i + 1}',
                style: ansiSans(size: 13, weight: FontWeight.w600),
              ),
            ),
          _CountRow(
            key: ValueKey('kitchen-shelves-$i'),
            label: 'Shelves',
            value: oven.shelves,
            picks: const [1, 2, 3, 4],
            min: 1,
            max: 8,
            onChanged: (n) => onChanged(_oven(i, oven.copyWith(shelves: n))),
          ),
          _CountRow(
            key: ValueKey('kitchen-sheets-$i'),
            label: 'Baking sheets that fit on a shelf',
            value: oven.sheets,
            picks: const [1, 2, 3],
            min: 1,
            max: 6,
            onChanged: (n) => onChanged(_oven(i, oven.copyWith(sheets: n))),
          ),
        ],
        const SizedBox(height: 4),
        Text('Hob rings', style: ansiSans(size: 13, weight: FontWeight.w600)),
        _CountRow(
          key: const ValueKey('kitchen-small'),
          label: 'Small',
          counted: true,
          value: kitchen.small,
          picks: const [0, 1, 2, 3, 4],
          min: 0,
          max: 8,
          onChanged: (n) => onChanged(kitchen.copyWith(small: n)),
        ),
        _CountRow(
          key: const ValueKey('kitchen-medium'),
          label: 'Medium',
          counted: true,
          value: kitchen.medium,
          picks: const [0, 1, 2, 3, 4],
          min: 0,
          max: 8,
          onChanged: (n) => onChanged(kitchen.copyWith(medium: n)),
        ),
        _CountRow(
          key: const ValueKey('kitchen-large'),
          label: 'Large',
          counted: true,
          value: kitchen.large,
          picks: const [0, 1, 2, 3, 4],
          min: 0,
          max: 8,
          onChanged: (n) => onChanged(kitchen.copyWith(large: n)),
        ),
      ],
    );
  }

  HomeKitchen _oven(int i, HomeOven oven) =>
      kitchen.copyWith(ovens: [...kitchen.ovens]..[i] = oven);
}

/// A label over number chips and `…`, which opens a −/+ stepper in place,
/// as it does for a portion. A value that is not a pick opens in the
/// stepper, so the row always shows the value on file.
class _CountRow extends HookWidget {
  const _CountRow({
    required this.label,
    required this.value,
    required this.picks,
    required this.min,
    required this.max,
    required this.onChanged,
    this.counted = false,
    super.key,
  });

  final String label;

  /// A ring size: its name in bold with the count right-aligned in green,
  /// as the portion rows above it on Account read.
  final bool counted;
  final int value;
  final List<int> picks;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final isPick = picks.contains(value);
    final custom = useState(!isPick);
    useEffect(() {
      if (!isPick) custom.value = true;
      return null;
    }, [value]);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (counted)
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: ansiSans(size: 13, weight: FontWeight.w600),
                  ),
                ),
                Text(
                  '×$value',
                  style: ansiMono(size: 12, color: AnsiColors.herbDeep),
                ),
              ],
            )
          else
            Text(label, style: ansiSans(size: 13, color: AnsiColors.muted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final pick in picks)
                AnsiChip(
                  mono: true,
                  label: '$pick',
                  selected: !custom.value && pick == value,
                  onTap: () {
                    custom.value = false;
                    onChanged(pick);
                  },
                ),
              AnsiChip(
                mono: true,
                label: '…',
                selected: custom.value,
                onTap: () => custom.value = true,
              ),
            ],
          ),
          if (custom.value)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  FButton.icon(
                    variant: FButtonVariant.ghost,
                    onPress: value > min ? () => onChanged(value - 1) : null,
                    child: const Icon(FLucideIcons.minus, size: 16),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '$value',
                      textAlign: TextAlign.center,
                      style: ansiMono(size: 15, weight: FontWeight.w600),
                    ),
                  ),
                  FButton.icon(
                    variant: FButtonVariant.ghost,
                    onPress: value < max ? () => onChanged(value + 1) : null,
                    child: const Icon(FLucideIcons.plus, size: 16),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Account → this home → Kitchen: the chips, saving as you tap; before it is
/// set, a line saying so and *Set it now*.
class HomeKitchenSection extends HookConsumerWidget {
  const HomeKitchenSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kitchen = ref.watch(homeKitchenProvider).asData?.value;
    final opened = useState(false);
    void save(HomeKitchen next) {
      final repo = ref.read(homeKitchenRepositoryProvider);
      unawaited(
        ref.write(context, 'save the kitchen', () => repo.setKitchen(next)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AnsiMicroLabel('Kitchen'),
        const SizedBox(height: 6),
        if (kitchen != null || opened.value)
          HomeKitchenChips(
            kitchen: kitchen ?? HomeKitchen.firstGuess,
            onChanged: save,
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Not set yet', style: ansiSans(size: 14)),
                    const SizedBox(height: 2),
                    Text(
                      'You’ll be asked the first time you plan a feast',
                      style: ansiMono(size: 10.5, color: AnsiColors.muted),
                    ),
                  ],
                ),
              ),
              AnsiTap(
                onTap: () => opened.value = true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Set it now ›',
                  style: ansiMono(size: 12, color: AnsiColors.herbDeep),
                ),
              ),
            ],
          ),
      ],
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
        const SizedBox(height: 12),
        const AnsiMicroLabel('Kitchen'),
        HomeKitchenChips(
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
