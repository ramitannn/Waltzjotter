import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';

void main() {
  group('Box', () {
    const box = Box(x: 0, y: 0, width: 40, height: 20);

    test('contains respects rotation and slop', () {
      expect(box.contains(39, 19), isTrue);
      expect(box.contains(45, 10), isFalse);
      expect(box.contains(45, 10, 6), isTrue);
      const turned = Box(
        x: 0,
        y: 0,
        width: 40,
        height: 20,
        rotation: math.pi / 2,
      );
      // Now 20 wide and 40 tall about (20, 10).
      expect(turned.contains(20, 28), isTrue);
      expect(turned.contains(36, 10), isFalse);
    });

    test('resizeCorner keeps the top-left corner fixed', () {
      final r = box.resizeCorner(100, 50);
      expect([r.x, r.y, r.width, r.height], [0, 0, 100, 50]);
      expect(box.resizeCorner(-50, -50).width, 8); // never below minSize

      final uniform = box.resizeCorner(80, 0, keepAspect: true);
      expect([uniform.width, uniform.height], [80, 40]);

      final line = box.resizeCorner(100, 90, keepHeight: true);
      expect([line.width, line.height], [100, 20]);
    });

    test('resizeCorner works in the rotated frame', () {
      const turned = Box(
        x: 0,
        y: 0,
        width: 40,
        height: 20,
        rotation: math.pi / 2,
      );
      // Rotated a quarter turn, its own top-left corner sits at (30, -10).
      final r = turned.resizeCorner(30 - 30, -10 + 60);
      expect(r.width, closeTo(60, 1e-9));
      expect(r.height, closeTo(30, 1e-9));
      // The fixed corner has not moved.
      final again = r.resizeCorner(30 - 30, -10 + 60);
      expect(again.x, closeTo(r.x, 1e-9));
      expect(again.y, closeTo(r.y, 1e-9));
    });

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
