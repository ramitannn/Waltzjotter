import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/stroke_outline.dart';

void main() {
  ({double minX, double maxX, double minY, double maxY}) bounds(
    List<double> o,
  ) {
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (var i = 0; i < o.length; i += 2) {
      minX = math.min(minX, o[i]);
      maxX = math.max(maxX, o[i]);
      minY = math.min(minY, o[i + 1]);
      maxY = math.max(maxY, o[i + 1]);
    }
    return (minX: minX, maxX: maxX, minY: minY, maxY: maxY);
  }

  test('empty input gives an empty outline', () {
    expect(strokeOutline([], minWidth: 1, maxWidth: 4), isEmpty);
  });

  test('single sample gives a circle of the pressure width', () {
    final o = strokeOutline(
      [(x: 10, y: 10, pressure: 1)],
      minWidth: 2,
      maxWidth: 6,
    );
    final b = bounds(o);
    expect(b.maxX - b.minX, closeTo(6, 0.01));
    expect(b.maxY - b.minY, closeTo(6, 0.01));
  });

  test('horizontal line at full pressure is maxWidth tall', () {
    final o = strokeOutline(
      [for (var x = 0; x <= 100; x += 2) (x: x.toDouble(), y: 50, pressure: 1)],
      minWidth: 2,
      maxWidth: 8,
    );
    final b = bounds(o);
    expect(b.maxY - b.minY, closeTo(8, 0.01));
    // Round caps extend past both ends by the radius.
    expect(b.minX, closeTo(-4, 0.01));
    expect(b.maxX, closeTo(104, 0.01));
  });

  test('stroke reaches the last raw sample despite smoothing', () {
    final o = strokeOutline(
      [
        (x: 0, y: 0, pressure: 0.5),
        (x: 10, y: 0, pressure: 0.5),
        (x: 20, y: 0, pressure: 0.5),
      ],
      minWidth: 2,
      maxWidth: 2,
    );
    expect(bounds(o).maxX, closeTo(21, 0.01));
  });

  test('pixel-snapped zigzag input is smoothed', () {
    // Alternating 1 px steps, like integer pen coordinates on a shallow line.
    final raw = [
      for (var i = 0; i < 60; i++)
        (x: i * 2.0, y: (i.isEven ? 0.0 : 1.0), pressure: 1.0),
    ];
    final o = strokeOutline(raw, minWidth: 2, maxWidth: 2);
    // Ends keep the raw first and last samples, so measure the middle only.
    // Without smoothing the band would be 1 px + width = 3 px tall.
    final middle = <double>[
      for (var i = 0; i < o.length; i += 2)
        if (o[i] > 20 && o[i] < 100) ...[o[i], o[i + 1]],
    ];
    final b = bounds(middle);
    expect(b.maxY - b.minY, lessThan(2.6));
  });
}
