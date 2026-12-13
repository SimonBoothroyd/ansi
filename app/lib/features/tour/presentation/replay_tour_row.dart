/// Account's one door to the tour: *Replay the welcome tour*, under this
/// device, because the tour is seen per phone.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../domain/tour.dart';
import 'tour_steps.dart';

class ReplayTourRow extends StatelessWidget with FItemMixin {
  const ReplayTourRow({super.key});

  @override
  Widget build(BuildContext context) => FItem(
    prefix: const Icon(FLucideIcons.rotateCcw),
    title: const Text(kReplayWelcome),
    suffix: const Icon(FLucideIcons.chevronRight),
    onPress: () => unawaited(
      replayWelcomeTour(ProviderScope.containerOf(context, listen: false)),
    ),
  );
}
