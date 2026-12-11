import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

/// Horizontal stroke from x = 0 to 100 at height [y], every 10 units.
Stroke line({double y = 0, double pressure = 0.5}) {
  final s = Stroke(
    brush: StrokeBrush.pencil,
    color: 0xFF0A84FF,
    minWidth: 1,
    maxWidth: 3,
    unit: 1,
  );
  for (var i = 0; i <= 10; i++) {
    s.add(i * 10, y, pressure, Duration(milliseconds: 100 + i * 7));
  }
  return s..seal();
}

void main() {
  group('Stroke storage', () {
    test('packs samples and grows past its initial capacity', () {
      final s = Stroke(
        brush: StrokeBrush.pen,
        color: 0xFF000000,
        minWidth: 1,
        maxWidth: 2,
        unit: 1,
      );
      for (var i = 0; i < 200; i++) {
        s.add(
          i.toDouble(),
          -i.toDouble(),
          i / 200,
          Duration(milliseconds: 1000 + i),
        );
      }
      s.seal();
      expect(s.length, 200);
      expect((s.x(150), s.y(150)), (150, -150));
      expect(s.pressure(100), closeTo(0.5, 1e-6));
      expect(s.timeMs(10), closeTo(10, 1e-6));
      expect(s.sampleBounds, const Bounds(0, -199, 199, 0));
      expect(s.bounds, const Bounds(-1, -200, 200, 1));
      expect(s.samples.length, 200 * Stroke.stride);
    });

    test('sealed constructor measures bounds and pressure', () {
      final s = Stroke.sealed(
        brush: StrokeBrush.pen,
        color: 0,
        minWidth: 1,
        maxWidth: 1,
        unit: 1,
        samples: Float32List.fromList([5, 1, 0.2, 0, -3, 4, 0.6, 8]),
      );
      expect(s.isSealed, isTrue);
      expect(s.sampleBounds, const Bounds(-3, 1, 5, 4));
      expect(s.averagePressure, closeTo(0.4, 1e-6));
    });
  });

  group('Stroke edits', () {
    test('translate moves samples, bounds and the cached outline', () {
      final s = line();
      final before = Float32List.fromList(s.outline());
      s.translate(5, -2);
      expect((s.x(0), s.y(0)), (5, -2));
      expect(s.sampleBounds, const Bounds(5, -2, 105, -2));
      final after = s.outline();
      expect(after[0], closeTo(before[0] + 5, 1e-4));
      expect(after[1], closeTo(before[1] - 2, 1e-4));
    });

    test('pieces keep the parent shade', () {
      final s = line(pressure: 0.8);
      final piece = s.piece(Float32List.fromList([0, 0, 0.1, 0, 5, 0, 0.1, 1]));
      expect(piece.averagePressure, closeTo(0.8, 1e-6));
      expect(piece.color, s.color);
      expect(piece.brush, s.brush);
    });

    test('transformed is a copy with scaled widths', () {
      final s = line();
      final t = s.transformed(Similarity.about(0, 0, scale: 2));
      expect((s.x(10), s.y(10)), (100, 0));
      expect(t.x(10), closeTo(200, 1e-4));
      expect(t.maxWidth, 6);
      expect(t.unit, 2);
      expect(identical(t.samples.buffer, s.samples.buffer), isFalse);
    });

    test('withColor copies the samples', () {
      final s = line();
      final red = s.withColor(0xFFFF3B30)..translate(10, 0);
      expect(red.color, 0xFFFF3B30);
      expect(s.x(0), 0);
    });
  });

  group('Stroke width shaping', () {
    /// Height of the outline of a horizontal stroke: its drawn width.
    double drawnWidth(StrokeBrush brush, double msPerSample, double p) {
      final s = Stroke(
        brush: brush,
        color: 0,
        minWidth: 2,
        maxWidth: 10,
        unit: 1,
      );
      for (var i = 0; i <= 40; i++) {
        s.add(
          i * 3,
          0,
          p,
          Duration(microseconds: (i * msPerSample * 1000).round()),
        );
      }
      s.seal();
      final o = s.outline();
      var top = 0.0;
      var bottom = 0.0;
      // Middle third only, away from the round caps.
      for (var i = 0; i < o.length; i += 2) {
        if (o[i] < 40 || o[i] > 80) continue;
        top = o[i + 1] < top ? o[i + 1] : top;
        bottom = o[i + 1] > bottom ? o[i + 1] : bottom;
      }
      return bottom - top;
    }

    test('fast strokes thin pencil and highlighter, not pen', () {
      for (final b in [StrokeBrush.pencil, StrokeBrush.highlighter]) {
        expect(
          drawnWidth(b, 0.5, 0.8),
          lessThan(drawnWidth(b, 10, 0.8) * 0.9),
          reason: b.name,
        );
      }
      expect(
        drawnWidth(StrokeBrush.pen, 0.5, 0.8),
        closeTo(drawnWidth(StrokeBrush.pen, 10, 0.8), 0.01),
      );
    });

    test('highlighter ignores pressure', () {
      expect(
        drawnWidth(StrokeBrush.highlighter, 10, 0.1),
        closeTo(drawnWidth(StrokeBrush.highlighter, 10, 1), 0.01),
      );
      expect(
        drawnWidth(StrokeBrush.pen, 10, 0.1),
        lessThan(drawnWidth(StrokeBrush.pen, 10, 1)),
      );
    });
  });

  group('Stroke queries', () {
    test('hit allows for width and tests between samples', () {
      final s = line();
      // Half width 1 plus radius 0.5 reaches 1.5 from the centre line.
      expect(s.hit(55, 1.4, 0.5), isTrue);
      expect(s.hit(55, 1.6, 0.5), isFalse);
      expect(s.hit(200, 0, 5), isFalse);
    });

    test('predictTip extrapolates and caps the distance', () {
      final s = line();
      // 10 units per 7 ms; 14 ms ahead would be 20 units, capped to 5.
      final tip = s.predictTip(const Duration(milliseconds: 14), 5)!;
      expect(tip.x, closeTo(105, 1e-4));
      expect(tip.y, 0);
    });
  });
}
