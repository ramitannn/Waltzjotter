import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/shape_snap.dart';

void main() {
  /// Packs points as samples, 8 ms apart, pressure 0.5.
  Float32List pack(List<(double, double)> points) => Float32List.fromList([
    for (final (i, (x, y)) in points.indexed) ...[x, y, 0.5, i * 8.0],
  ]);

  Float32List? snap(List<(double, double)> points) => snapShape(
    pack(points),
    points.length,
    minSize: 24,
    step: 2,
    pressure: 0.4,
  );

  /// Wobble of up to [amp] units, so shapes look hand-drawn.
  double wobble(int i, double amp) => amp * math.sin(i * 1.7);

  List<(double, double)> xy(Float32List s) => [
    for (var i = 0; i < s.length; i += 4) (s[i], s[i + 1]),
  ];

  test('a wobbly line snaps to the straight line between its ends', () {
    final s = snap([for (var i = 0; i <= 40; i++) (i * 5.0, wobble(i, 3))])!;
    final p = xy(s);
    expect(p.first, (0, 0));
    expect(p.last.$1, 200);
    // Every point on the straight line from the first to the last.
    for (final (x, y) in p) {
      expect(y, closeTo(x / 200 * p.last.$2, 1e-3));
    }
    // Constant pressure, times spread over the drawing's 320 ms.
    expect(s[2], closeTo(0.4, 1e-6));
    expect(s[s.length - 1], closeTo(320, 1e-3));
  });

  test('a wobbly circle snaps to an ellipse', () {
    final p = xy(
      snap([
        for (var i = 0; i <= 64; i++)
          (
            100 + (50 + wobble(i, 3)) * math.cos(i * math.pi / 32),
            100 + (50 + wobble(i, 3)) * math.sin(i * math.pi / 32),
          ),
      ])!,
    );
    expect(p.first, p.last);
    // Every point is about 50 from the centre: round, no corners.
    final r = [
      for (final (x, y) in p)
        math.sqrt(math.pow(x - 100, 2) + math.pow(y - 100, 2)),
    ];
    expect(r.reduce(math.max) - r.reduce(math.min), lessThan(8));
  });

  test('a wobbly rectangle snaps to its bounds, closed', () {
    final raw = <(double, double)>[
      for (var x = 0.0; x < 200; x += 5) (x, wobble(x.toInt(), 2)),
      for (var y = 0.0; y < 100; y += 5) (200 + wobble(y.toInt(), 2), y),
      for (var x = 200.0; x > 0; x -= 5) (x, 100 + wobble(x.toInt(), 2)),
      for (var y = 100.0; y >= 0; y -= 5) (wobble(y.toInt(), 2), y),
    ];
    final p = xy(snap(raw)!);
    expect(p.first, p.last);
    // Every point lies on an edge of the bounds.
    final l = p.map((q) => q.$1).reduce(math.min);
    final r = p.map((q) => q.$1).reduce(math.max);
    final t = p.map((q) => q.$2).reduce(math.min);
    final b = p.map((q) => q.$2).reduce(math.max);
    for (final (x, y) in p) {
      final onEdge =
          (x - l).abs() < 1e-3 ||
          (x - r).abs() < 1e-3 ||
          (y - t).abs() < 1e-3 ||
          (y - b).abs() < 1e-3;
      expect(onEdge, isTrue, reason: '($x, $y)');
    }
  });

  test('writing, open curves and tiny shapes stay as drawn', () {
    // An open arc (a "C").
    expect(
      snap([
        for (var i = 0; i <= 40; i++)
          (100 * math.cos(i * math.pi / 40), 100 * math.sin(i * math.pi / 40)),
      ]),
      isNull,
    );
    // A zigzag.
    expect(
      snap([for (var i = 0; i <= 20; i++) (i * 10.0, i.isEven ? 0 : 40)]),
      isNull,
    );
    // A circle smaller than minSize.
    expect(
      snap([
        for (var i = 0; i <= 32; i++)
          (5 * math.cos(i * math.pi / 16), 5 * math.sin(i * math.pi / 16)),
      ]),
      isNull,
    );
  });
}
