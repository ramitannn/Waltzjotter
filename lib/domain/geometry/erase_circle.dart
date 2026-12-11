import 'dart:math' as math;
import 'dart:typed_data';

/// Cuts a circle out of a polyline of packed samples.
///
/// [data] holds [length] samples of [stride] floats, the first two being x
/// and y; every channel is interpolated linearly at the cut points. Returns
/// null if the circle (centre [cx], [cy], radius [r]) misses the polyline,
/// otherwise the surviving pieces (possibly none), each with at least two
/// samples.
List<Float32List>? eraseCircle(
  Float32List data,
  int length,
  int stride,
  double cx,
  double cy,
  double r,
) {
  if (length == 0) return null;
  final r2 = r * r;
  bool inside(int i) {
    final dx = data[i * stride] - cx;
    final dy = data[i * stride + 1] - cy;
    return dx * dx + dy * dy <= r2;
  }

  if (length == 1) return inside(0) ? const [] : null;

  final pieces = <Float32List>[];
  var current = <double>[];
  var touched = false;

  void addSample(int i) {
    for (var k = 0; k < stride; k++) {
      current.add(data[i * stride + k]);
    }
  }

  void addLerp(int a, double t) {
    for (var k = 0; k < stride; k++) {
      final va = data[a * stride + k];
      final vb = data[(a + 1) * stride + k];
      current.add(va + (vb - va) * t);
    }
  }

  void finish() {
    if (current.length >= stride * 2) pieces.add(Float32List.fromList(current));
    current = <double>[];
  }

  final firstInside = inside(0);
  if (firstInside) {
    touched = true;
  } else {
    addSample(0);
  }

  var prevInside = firstInside;
  for (var i = 1; i < length; i++) {
    final nowInside = inside(i);
    final a = i - 1;
    if (!prevInside && !nowInside) {
      final hits = _crossings(data, a, stride, cx, cy, r2);
      if (hits != null) {
        // Passes through the circle between two outside samples.
        touched = true;
        addLerp(a, hits.$1);
        finish();
        addLerp(a, hits.$2);
      }
      addSample(i);
    } else if (!prevInside && nowInside) {
      touched = true;
      addLerp(a, _crossings(data, a, stride, cx, cy, r2)?.$1 ?? 1);
      finish();
    } else if (prevInside && !nowInside) {
      touched = true;
      addLerp(a, _crossings(data, a, stride, cx, cy, r2)?.$2 ?? 0);
      addSample(i);
    } else {
      touched = true;
    }
    prevInside = nowInside;
  }
  finish();
  return touched ? pieces : null;
}

/// Where segment a..a+1 enters and leaves the circle, as fractions in
/// [0, 1], or null if it misses.
(double, double)? _crossings(
  Float32List d,
  int a,
  int stride,
  double cx,
  double cy,
  double r2,
) {
  final ax = d[a * stride];
  final ay = d[a * stride + 1];
  final dx = d[(a + 1) * stride] - ax;
  final dy = d[(a + 1) * stride + 1] - ay;
  final fx = ax - cx;
  final fy = ay - cy;
  final qa = dx * dx + dy * dy;
  if (qa == 0) return null;
  final qb = 2 * (fx * dx + fy * dy);
  final qc = fx * fx + fy * fy - r2;
  final disc = qb * qb - 4 * qa * qc;
  if (disc < 0) return null;
  final root = math.sqrt(disc);
  final t1 = (-qb - root) / (2 * qa);
  final t2 = (-qb + root) / (2 * qa);
  if (t2 < 0 || t1 > 1) return null;
  return (t1.clamp(0.0, 1.0), t2.clamp(0.0, 1.0));
}
