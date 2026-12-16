/// Where a feast's timers ring: *Ring on this phone* at the foot of the
/// phone's Timers sheet, and *Also ringing on* under the desk's timers.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/ansi_theme.dart';
import '../../../core/theme/ansi_tokens.dart';
import '../../../shared/write.dart';
import '../data/push_providers.dart';
import '../domain/push.dart';
import 'push_runner.dart';

/// *Ring on this phone*: this device's own switch, at the foot of the
/// phone's Timers sheet and under *Also ringing on* on a wide screen. Starts
/// on once the device is registered; off quiets this device and no other.
/// Shown only where push can reach (a phone with Firebase in its build, a
/// browser that has push). In a browser that has not asked for
/// notifications yet, turning it on asks, from that tap.
class RingHereRow extends ConsumerWidget {
  const RingHereRow({this.divided = true, super.key});

  /// A rule above it: off where *Also ringing on* draws one already.
  final bool divided;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final here = ref.watch(pushRunnerProvider);
    if (!here.available) return const SizedBox.shrink();
    final id = here.deviceId;
    final devices = id == null
        ? const <PushDeviceRow>[]
        : ref.watch(pushDevicesProvider).asData?.value ?? const [];
    final mine = devices.where((d) => d.id == id).firstOrNull;
    final on = id != null && (mine?.rings ?? true);
    final noun = (mine?.form ?? here.form).name;
    final title = 'Ring on this $noun';

    return Container(
      key: const ValueKey('ring-here'),
      padding: EdgeInsets.only(top: divided ? 14 : 10),
      decoration: divided
          ? const BoxDecoration(
              border: Border(top: BorderSide(color: AnsiColors.line)),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ansiSans(size: 14)),
                const SizedBox(height: 2),
                Text(
                  'Every timer in this feast rings here, even with Ansi '
                  'closed.',
                  style: ansiSans(size: 12, color: AnsiColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FSwitch(
            semanticsLabel: title,
            value: on,
            onChange: (v) => unawaited(_set(context, ref, id, mine, on: v)),
          ),
        ],
      ),
    );
  }

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    String? id,
    PushDeviceRow? mine, {
    required bool on,
  }) async {
    if (id == null) {
      // Not registered yet: a browser asks for notifications from this tap.
      if (on) await ref.read(pushRunnerProvider.notifier).enable();
      return;
    }
    await ref.writeOk(
      context,
      'change where timers ring',
      () => ref.read(pushDeviceRepositoryProvider).setRings(id, on: on),
    );
  }
}

/// *Also ringing on Ada’s and Jun’s phones*: the other devices of the home
/// that ring. Nothing when none does.
class AlsoRingingLine extends ConsumerWidget {
  const AlsoRingingLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Said whether or not this device can ring itself: it is the others'.
    final here = ref.watch(pushRunnerProvider);
    if (!here.signedIn) return const SizedBox.shrink();
    final devices = ref.watch(pushDevicesProvider).asData?.value;
    final words = alsoRingingOn([
      for (final d in devices ?? const <PushDeviceRow>[])
        if (d.id != here.deviceId) d,
    ]);
    if (words == null) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('also-ringing'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AnsiColors.line)),
      ),
      child: Row(
        children: [
          const Icon(FLucideIcons.bell, size: 13, color: AnsiColors.herb),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'Also ringing on $words',
              style: ansiSans(size: 11.5, color: AnsiColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}
