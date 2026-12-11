import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/ui/canvas/input/pen_proximity.dart';

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  group('PenProximity', () {
    test('touch allowed before the pen is ever seen', () {
      expect(PenProximity().isNear(ms(1000)), isFalse);
    });

    test('near while the pen is down, however long ago it moved', () {
      final pen = PenProximity()..penEvent(ms(0), down: true);
      expect(pen.isNear(ms(10000)), isTrue);
    });

    test('near during hover and the grace period, then clear', () {
      final pen = PenProximity()..penEvent(ms(100), down: false);
      expect(pen.isNear(ms(100)), isTrue);
      expect(pen.isNear(ms(600)), isTrue);
      expect(pen.isNear(ms(601)), isFalse);
    });

    test('lifting the pen starts the grace period', () {
      final pen = PenProximity()
        ..penEvent(ms(0), down: true)
        ..penEvent(ms(2000), down: false);
      expect(pen.isNear(ms(2400)), isTrue);
      expect(pen.isNear(ms(2600)), isFalse);
    });
  });
}
