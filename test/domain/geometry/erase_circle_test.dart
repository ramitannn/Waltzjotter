import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/erase_circle.dart';

/// Horizontal line of samples (x, y, value) from x = 0 to 100 at y = 0.
Float32List line(int count) => Float32List.fromList([
  for (var i = 0; i < count; i++) ...[i * 100 / (count - 1), 0, i.toDouble()],
]);

void main() {
  group('eraseCircle', () {
    test('a miss returns null', () {
      expect(eraseCircle(line(11), 11, 3, 50, 30, 5), isNull);
    });

    test('a cut through the middle leaves two pieces ending on the rim', () {
      final pieces = eraseCircle(line(11), 11, 3, 50, 0, 5)!;
      expect(pieces, hasLength(2));
      final left = pieces[0];
      final right = pieces[1];
      expect(left[0], 0);
      expect(left[left.length - 3], closeTo(45, 1e-4));
      expect(right[0], closeTo(55, 1e-4));
      expect(right[right.length - 3], 100);
    });

    test('other channels are interpolated at the cut', () {
      final pieces = eraseCircle(line(11), 11, 3, 50, 0, 5)!;
      // x = 45 lies halfway between samples 4 and 5.
      expect(pieces[0][pieces[0].length - 1], closeTo(4.5, 1e-4));
    });

    test('a circle between two sparse samples still cuts', () {
      final pieces = eraseCircle(line(2), 2, 3, 50, 0, 5)!;
      expect(pieces, hasLength(2));
      expect(pieces[0][3], closeTo(45, 1e-4));
      expect(pieces[1][0], closeTo(55, 1e-4));
    });

    test('erasing an end leaves one piece', () {
      final pieces = eraseCircle(line(11), 11, 3, 0, 0, 15)!;
      expect(pieces, hasLength(1));
      expect(pieces[0][0], closeTo(15, 1e-4));
    });

    test('covering the whole line leaves nothing', () {
      expect(eraseCircle(line(11), 11, 3, 50, 0, 80), isEmpty);
    });

    test('a single sample is erased or missed whole', () {
      final dot = Float32List.fromList([10, 10, 0]);
      expect(eraseCircle(dot, 1, 3, 10, 11, 2), isEmpty);
      expect(eraseCircle(dot, 1, 3, 30, 30, 2), isNull);
    });
  });
}
