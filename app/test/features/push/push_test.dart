// Push's words and the shapes a device hands over: what a device is called,
// *Also ringing on* said the way the board says it, and a tap read back.
import 'package:ansi/features/push/domain/push.dart';
import 'package:flutter_test/flutter_test.dart';

PushDeviceRow _d(String name, PushForm form, {bool rings = true, String? id}) =>
    PushDeviceRow(
      id: id ?? '$name-${form.name}',
      memberId: name,
      memberName: name,
      form: form,
      rings: rings,
    );

void main() {
  group('pushFormFor', () {
    test('a browser with no touch is a computer, whatever its size', () {
      expect(
        pushFormFor(web: true, touch: false, shortestSide: 900),
        PushForm.computer,
      );
    });

    test('a short side of 600 or more is a tablet', () {
      expect(
        pushFormFor(web: true, touch: true, shortestSide: 820),
        PushForm.tablet,
      );
      expect(
        pushFormFor(web: false, touch: true, shortestSide: 600),
        PushForm.tablet,
      );
      expect(
        pushFormFor(web: false, touch: true, shortestSide: 412),
        PushForm.phone,
      );
    });
  });

  group('alsoRingingOn', () {
    test('two people’s phones are one group, as the board says it', () {
      expect(
        alsoRingingOn([_d('Ada', PushForm.phone), _d('Jun', PushForm.phone)]),
        'Ada’s and Jun’s phones',
      );
    });

    test('one device is singular; forms go phones, tablets, computers', () {
      expect(alsoRingingOn([_d('Ada', PushForm.tablet)]), 'Ada’s tablet');
      expect(
        alsoRingingOn([
          _d('Ada', PushForm.computer),
          _d('Ada', PushForm.tablet),
          _d('Jun', PushForm.phone),
        ]),
        'Jun’s phone, Ada’s tablet and Ada’s computer',
      );
    });

    test('one person’s two phones say their name once, and phones', () {
      expect(
        alsoRingingOn([
          _d('Ada', PushForm.phone, id: 'a1'),
          _d('Ada', PushForm.phone, id: 'a2'),
        ]),
        'Ada’s phones',
      );
    });

    test('a device turned off, or with no name yet, is not said', () {
      expect(
        alsoRingingOn([
          _d('Ada', PushForm.phone, rings: false),
          const PushDeviceRow(
            id: 'x',
            memberId: 'm',
            form: PushForm.phone,
            rings: true,
          ),
        ]),
        isNull,
      );
      expect(alsoRingingOn(const []), isNull);
    });
  });

  test('andList joins the way a sentence does', () {
    expect(andList(const []), '');
    expect(andList(const ['a']), 'a');
    expect(andList(const ['a', 'b']), 'a and b');
    expect(andList(const ['a', 'b', 'c']), 'a, b and c');
  });

  group('pushTapFrom', () {
    test('reads a Stop on a feast timer with its ids', () {
      final tap = pushTapFrom({
        'action': 'stop',
        'data': {
          'kind': 'feast_timer',
          'feast_id': 'f-1',
          'task_id': 'in',
          'route': '/feasts/f-1',
          'ignored': 3,
        },
      })!;
      expect(tap.kind, PushActionKind.stop);
      expect(tap.isFeastTimer, isTrue);
      expect(tap.feastId, 'f-1');
      expect(tap.taskId, 'in');
      expect(tap.route, '/feasts/f-1');
      expect(tap.data.containsKey('ignored'), isFalse);
    });

    test('+1 min and a plain tap', () {
      expect(
        pushTapFrom({'action': 'add_minute', 'data': <String, String>{}})!.kind,
        PushActionKind.addMinute,
      );
      expect(
        pushTapFrom({
          'action': 'open',
          'data': {'kind': 'feast_planned'},
        })!.isFeastTimer,
        isFalse,
      );
    });

    test('anything else is no tap', () {
      expect(pushTapFrom(null), isNull);
      expect(
        pushTapFrom({'action': 'dance', 'data': <String, String>{}}),
        isNull,
      );
      expect(pushTapFrom({'action': 'stop'}), isNull);
    });
  });

  test('an address says how the server reaches it', () {
    const fcm = FcmAddress('tok');
    expect(fcm.platform, 'android');
    expect(fcm.token, 'tok');
    const webPush = WebPushAddress(
      endpoint: 'https://push.example/abc',
      p256dh: 'p',
      auth: 'a',
    );
    expect(webPush.platform, 'web');
    expect(webPush.token, 'https://push.example/abc');
    expect(webPush.keys, {'p256dh': 'p', 'auth': 'a'});
  });
}
