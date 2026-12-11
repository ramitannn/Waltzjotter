import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/lasso.dart';

const square = [0.0, 0.0, 10.0, 0.0, 10.0, 10.0, 0.0, 10.0];

void main() {
  group('pointInPolygon', () {
    test('inside and outside a square', () {
      expect(pointInPolygon(square, 5, 5), isTrue);
      expect(pointInPolygon(square, 15, 5), isFalse);
      expect(pointInPolygon(square, -1, 5), isFalse);
    });

    test('concave loop excludes the notch', () {
      // U shape: notch from x 4..6, y 0..6 is outside.
      const u = [
        0.0,
        0.0,
        4.0,
        0.0,
        4.0,
        6.0,
        6.0,
        6.0,
        6.0,
        0.0,
        10.0,
        0.0,
        10.0,
        10.0,
        0.0,
        10.0,
      ];
      expect(pointInPolygon(u, 5, 3), isFalse);
      expect(pointInPolygon(u, 5, 8), isTrue);
      expect(pointInPolygon(u, 2, 3), isTrue);
    });
  });

  group('fractionInside', () {
    test('counts samples inside the loop', () {
      // Four samples (x, y, p): two inside, two outside.
      final data = Float32List.fromList([
        2, 2, 0, //
        8, 8, 0,
        12, 5, 0,
        20, 20, 0,
      ]);
      expect(fractionInside(data, 4, 3, square), 0.5);
    });

    test('degenerate loop selects nothing', () {
      final data = Float32List.fromList([1, 1, 0]);
      expect(fractionInside(data, 1, 3, const [0, 0, 5, 5]), 0);
    });
  });
}
