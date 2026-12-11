import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';

void main() {
  group('Similarity', () {
    test('default is the identity', () {
      expect(Similarity().apply(3, -4), (x: 3.0, y: -4.0));
    });

    test('about keeps its centre fixed', () {
      final t = Similarity.about(10, 20, scale: 2, rotation: 0.7);
      final c = t.apply(10, 20);
      expect(c.x, closeTo(10, 1e-9));
      expect(c.y, closeTo(20, 1e-9));
    });

    test('quarter turn is clockwise on screen (y down)', () {
      final p = Similarity(rotation: math.pi / 2).apply(1, 0);
      expect(p.x, closeTo(0, 1e-9));
      expect(p.y, closeTo(1, 1e-9));
    });

    test('scales distances from the centre', () {
      final p = Similarity.about(1, 1, scale: 3).apply(2, 1);
      expect(p.x, closeTo(4, 1e-9));
      expect(p.y, closeTo(1, 1e-9));
    });
  });
}
