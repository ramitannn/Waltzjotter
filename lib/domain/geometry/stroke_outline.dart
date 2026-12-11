import 'dart:math' as math;
import 'dart:typed_data';

/// One pen sample. Pressure is normalised to 0..1.
typedef InkSample = ({double x, double y, double pressure});

/// Builds the outline of a variable-width stroke as one closed polygon,
/// returned as flat coordinates `[x0, y0, x1, y1, ...]`.
///
/// Same approach as perfect-freehand: smooth the input, offset each point
/// along its normal by the pressure radius, and close with round caps. The
/// caller fills the polygon (ideally through quadratic curves between
/// midpoints), which gives smooth edges with no visible joins.
///
/// - [streamline] 0..1: how much each point is pulled towards the previous
///   smoothed point. Removes the stair-step of pixel-snapped pen input.
/// - [pressureEase] 0..1: smoothing for pressure, so width does not flicker.
/// - [minDistance]: samples closer than this to the last kept point are
///   dropped (in the same units as x and y).
///
/// The last raw sample is always kept so the stroke reaches the pen tip.
Float64List strokeOutline(
  List<InkSample> input, {
  required double minWidth,
  required double maxWidth,
  double streamline = 0.45,
  double pressureEase = 0.5,
  double minDistance = 0.35,
  int capSegments = 8,
}) {
  if (input.isEmpty) return Float64List(0);

  double radiusFor(double p) =>
      (minWidth + (maxWidth - minWidth) * p.clamp(0.0, 1.0)) / 2;

  // 1. Smooth positions and pressure.
  final xs = <double>[];
  final ys = <double>[];
  final rs = <double>[];
  var sx = input.first.x;
  var sy = input.first.y;
  var sp = input.first.pressure;
  xs.add(sx);
  ys.add(sy);
  rs.add(radiusFor(sp));

  final pull = 1 - streamline.clamp(0.0, 0.95);
  final ease = 1 - pressureEase.clamp(0.0, 0.95);
  for (var i = 1; i < input.length; i++) {
    final s = input[i];
    sx += (s.x - sx) * pull;
    sy += (s.y - sy) * pull;
    sp += (s.pressure - sp) * ease;
    if (_dist(sx, sy, xs.last, ys.last) < minDistance) continue;
    xs.add(sx);
    ys.add(sy);
    rs.add(radiusFor(sp));
  }
  final last = input.last;
  if (input.length > 1 &&
      _dist(last.x, last.y, xs.last, ys.last) >= minDistance) {
    xs.add(last.x);
    ys.add(last.y);
    rs.add(radiusFor(sp));
  }

  final n = xs.length;
  if (n == 1) return _circle(xs[0], ys[0], rs[0], capSegments * 2);

  // 2. Normals from central differences; reuse the previous normal where
  // the direction is undefined (pen paused or doubled back).
  final nx = Float64List(n);
  final ny = Float64List(n);
  var px = 0.0;
  var py = -1.0;
  for (var i = 0; i < n; i++) {
    final a = math.max(i - 1, 0);
    final b = math.min(i + 1, n - 1);
    final dx = xs[b] - xs[a];
    final dy = ys[b] - ys[a];
    final len = math.sqrt(dx * dx + dy * dy);
    if (len > 1e-6) {
      px = -dy / len;
      py = dx / len;
    }
    nx[i] = px;
    ny[i] = py;
  }

  // 3. Left side forward, end cap, right side back, start cap.
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    out
      ..add(xs[i] + nx[i] * rs[i])
      ..add(ys[i] + ny[i] * rs[i]);
  }
  _cap(out, xs[n - 1], ys[n - 1], rs[n - 1], nx[n - 1], ny[n - 1], capSegments);
  for (var i = n - 1; i >= 0; i--) {
    out
      ..add(xs[i] - nx[i] * rs[i])
      ..add(ys[i] - ny[i] * rs[i]);
  }
  _cap(out, xs[0], ys[0], rs[0], -nx[0], -ny[0], capSegments);
  return Float64List.fromList(out);
}

double _dist(double ax, double ay, double bx, double by) {
  final dx = ax - bx;
  final dy = ay - by;
  return math.sqrt(dx * dx + dy * dy);
}

/// Half circle from direction (nx, ny) round to (-nx, -ny), excluding both
/// ends (the side points already cover them).
void _cap(
  List<double> out,
  double cx,
  double cy,
  double r,
  double nx,
  double ny,
  int segments,
) {
  final start = math.atan2(ny, nx);
  for (var k = 1; k < segments; k++) {
    final a = start - math.pi * k / segments;
    out
      ..add(cx + math.cos(a) * r)
      ..add(cy + math.sin(a) * r);
  }
}

Float64List _circle(double cx, double cy, double r, int segments) {
  final out = Float64List(segments * 2);
  for (var k = 0; k < segments; k++) {
    final a = 2 * math.pi * k / segments;
    out[k * 2] = cx + math.cos(a) * r;
    out[k * 2 + 1] = cy + math.sin(a) * r;
  }
  return out;
}
