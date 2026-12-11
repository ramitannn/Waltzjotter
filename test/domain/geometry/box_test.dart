import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';

void main() {
  group('Box', () {
    const box = Box(x: 0, y: 0, width: 40, height: 20);

    test('unrotated bounds are the box itself', () {
      final b = box.bounds;
      expect([b.left, b.top, b.right, b.bottom], [0, 0, 40, 20]);
    });

    test('a quarter turn swaps width and height about the centre', () {
      final b = const Box(
        x: 0,
        y: 0,
        width: 40,
        height: 20,
        rotation: math.pi / 2,
      ).bounds;
      expect(b.left, closeTo(10, 1e-9));
      expect(b.top, closeTo(-10, 1e-9));
      expect(b.width, closeTo(20, 1e-9));
      expect(b.height, closeTo(40, 1e-9));
    });

    test('transform scales about the transform centre and adds rotation', () {
      final t = Similarity.about(0, 0, scale: 2, rotation: 0.5);
      final out = box.transformed(t);
      expect(out.width, 80);
      expect(out.height, 40);
      expect(out.rotation, 0.5);
      final c = t.apply(box.centreX, box.centreY);
      expect(out.centreX, closeTo(c.x, 1e-9));
      expect(out.centreY, closeTo(c.y, 1e-9));
    });
  });
}
