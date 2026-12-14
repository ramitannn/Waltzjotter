import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/data/services/handwriting.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

void main() {
  Stroke stroke(List<double> samples) => Stroke.sealed(
    brush: StrokeBrush.pen,
    color: 0xFF000000,
    minWidth: 2,
    maxWidth: 3,
    unit: 0.5,
    samples: Float32List.fromList(samples),
  );

  test('screenPoints scales, smooths and keeps the last point raw', () {
    // Stair-step from (0, 0) to (2, 2) in page units, zoom 2 (k = 2).
    final s = stroke([0, 0, 0.5, 0, 1, 0, 0.5, 8, 1, 1, 0.5, 16, 2, 2, 1, 24]);
    final p = Handwriting.screenPoints(s, 2);
    expect(p.sublist(0, 4), [0, 0, 0.5, 0]);
    // Second point pulled 55% of the way from (0, 0) to (2, 0).
    expect(p[4], closeTo(1.1, 1e-9));
    expect(p[5], 0);
    expect(p.sublist(12), [4, 4, 1, 24]);
  });

  test('screenPoints on an empty stroke is empty', () {
    expect(Handwriting.screenPoints(stroke([]), 1), isEmpty);
  });
}
