// Where a feast's timers ring, on screen: *Ring on this phone* under the
// phone's Timers, only where push can reach, writing this device's own row;
// and *Also ringing on* the home's other devices, under the desk's timers.
import 'package:ansi/features/push/data/push_providers.dart';
import 'package:ansi/features/push/domain/push.dart';
import 'package:ansi/features/push/domain/push_device_repository.dart';
import 'package:ansi/features/push/domain/push_ports.dart';
import 'package:ansi/features/push/presentation/push_runner.dart';
import 'package:ansi/features/push/presentation/ring_here.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import '../../helpers/pump_app.dart';

/// How often the switch asked to be turned on where nothing was registered.
var _enabled = 0;

class _Runner extends PushRunner {
  _Runner(this._here);

  final PushHere _here;

  @override
  PushHere build() => _here;

  @override
  Future<bool> enable() async {
    _enabled++;
    return true;
  }
}

class _Devices implements PushDeviceRepository {
  final rings = <String, bool>{};

  @override
  Future<void> setRings(String id, {required bool on}) async => rings[id] = on;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Platform implements PushPlatform {
  _Platform({required this.settings});

  final bool settings;
  int opened = 0;

  @override
  bool get available => true;

  @override
  bool get opensNotificationSettings => settings;

  @override
  Future<void> openNotificationSettings() async => opened++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _mine = PushDeviceRow(
  id: 'me',
  memberId: 'simon',
  memberName: 'Simon',
  form: PushForm.phone,
  rings: true,
);

const _others = [
  PushDeviceRow(
    id: 'a',
    memberId: 'ada',
    memberName: 'Ada',
    form: PushForm.phone,
    rings: true,
  ),
  PushDeviceRow(
    id: 'j',
    memberId: 'jun',
    memberName: 'Jun',
    form: PushForm.phone,
    rings: true,
  ),
  PushDeviceRow(
    id: 't',
    memberId: 'jun',
    memberName: 'Jun',
    form: PushForm.tablet,
    rings: false,
  ),
];

void main() {
  Future<(_Runner, _Devices)> pump(
    WidgetTester tester,
    Widget child, {
    PushHere here = const PushHere(available: true, deviceId: 'me'),
    List<PushDeviceRow> devices = const [_mine, ..._others],
    bool? allowed,
    _Platform? platform,
  }) async {
    _enabled = 0;
    final runner = _Runner(here);
    final repo = _Devices();
    await tester.pumpAnsiApp(
      child,
      overrides: [
        pushRunnerProvider.overrideWith(() => runner),
        pushDevicesProvider.overrideWith((ref) => Stream.value(devices)),
        pushDeviceRepositoryProvider.overrideWithValue(repo),
        pushNotificationsAllowedProvider.overrideWith((ref) async => allowed),
        if (platform != null) pushPlatformProvider.overrideWithValue(platform),
      ],
    );
    await tester.pump();
    return (runner, repo);
  }

  group('with notifications off', () {
    testWidgets('on Android the switch is off and greyed, the line says '
        'why, and *Open settings* opens them', (tester) async {
      final android = _Platform(settings: true);
      await pump(
        tester,
        const RingHereRow(),
        allowed: false,
        platform: android,
      );
      await tester.pump();
      final toggle = tester.widget<FSwitch>(find.byType(FSwitch));
      expect(toggle.value, isFalse);
      expect(toggle.enabled, isFalse);
      expect(
        find.text(
          'Notifications are off for Ansi in Android’s settings, so nothing '
          'rings here.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Open settings'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(android.opened, 1);
    });

    testWidgets('in a browser that refused, it says so with no button', (
      tester,
    ) async {
      await pump(
        tester,
        const RingHereRow(),
        allowed: false,
        platform: _Platform(settings: false),
      );
      await tester.pump();
      expect(
        find.text(
          'Notifications are blocked for this site in the browser’s '
          'settings.',
        ),
        findsOneWidget,
      );
      expect(find.text('Open settings'), findsNothing);
    });
  });

  testWidgets('Ring on this phone starts on, and off writes this row', (
    tester,
  ) async {
    final (_, repo) = await pump(tester, const RingHereRow());
    expect(find.text('Ring on this phone'), findsOneWidget);
    expect(
      find.text('Every timer in this feast rings here, even with Ansi closed.'),
      findsOneWidget,
    );
    final sw = tester.widget<FSwitch>(find.byType(FSwitch));
    expect(sw.value, isTrue);
    await tester.tap(find.byType(FSwitch));
    await tester.pumpAndSettle();
    expect(repo.rings, {'me': false});
  });

  testWidgets('a device push cannot reach offers no switch', (tester) async {
    await pump(tester, const RingHereRow(), here: PushHere.none);
    expect(find.byType(FSwitch), findsNothing);
  });

  testWidgets('a browser not yet asked turns it on by asking', (tester) async {
    final (_, repo) = await pump(
      tester,
      const RingHereRow(),
      here: const PushHere(available: true),
      devices: const [],
    );
    expect(tester.widget<FSwitch>(find.byType(FSwitch)).value, isFalse);
    await tester.tap(find.byType(FSwitch));
    await tester.pumpAndSettle();
    expect(_enabled, 1);
    expect(repo.rings, isEmpty);
  });

  testWidgets('a browser tablet not yet asked says tablet, and asks', (
    tester,
  ) async {
    await pump(
      tester,
      const RingHereRow(divided: false),
      here: const PushHere(available: true, form: PushForm.tablet),
      devices: const [],
    );
    expect(find.text('Ring on this tablet'), findsOneWidget);
    await tester.tap(find.byType(FSwitch));
    await tester.pumpAndSettle();
    expect(_enabled, 1);
  });

  testWidgets('a tablet says so', (tester) async {
    await pump(
      tester,
      const RingHereRow(),
      devices: const [
        PushDeviceRow(
          id: 'me',
          memberId: 'simon',
          form: PushForm.tablet,
          rings: false,
        ),
      ],
    );
    expect(find.text('Ring on this tablet'), findsOneWidget);
    expect(tester.widget<FSwitch>(find.byType(FSwitch)).value, isFalse);
  });

  testWidgets('Also ringing on names the others that ring, not this one', (
    tester,
  ) async {
    await pump(tester, const AlsoRingingLine());
    expect(find.text('Also ringing on Ada’s and Jun’s phones'), findsOneWidget);
  });

  testWidgets('Also ringing on is not said when nothing else rings', (
    tester,
  ) async {
    await pump(tester, const AlsoRingingLine(), devices: const [_mine]);
    expect(find.byKey(const ValueKey('also-ringing')), findsNothing);
  });
}
