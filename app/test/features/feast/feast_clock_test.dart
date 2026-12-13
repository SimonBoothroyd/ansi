import 'package:ansi/features/feast/domain/feast_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseClock', () {
    test('reads 24-hour times as minutes since midnight', () {
      expect(parseClock('13:30'), 810);
      expect(parseClock('00:00'), 0);
      expect(parseClock('9:05'), 545);
      expect(parseClock(' 23:59 '), 1439);
    });

    test('refuses anything that is not a time on the day', () {
      for (final text in ['24:00', '13:3', '1330', '13:60', 'noon', '']) {
        expect(() => parseClock(text), throwsFormatException, reason: text);
      }
    });
  });

  group('formatClock', () {
    test('writes HH:MM', () {
      expect(formatClock(810), '13:30');
      expect(formatClock(5), '00:05');
    });

    test('a time off the day reads as wrong rather than wrapping', () {
      expect(formatClock(-15), '-00:15');
      expect(formatClock(kMinutesInDay + 60), '25:00');
    });
  });
}
