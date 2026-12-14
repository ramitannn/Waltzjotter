import 'dart:math' as math;
import 'dart:typed_data';

/// Recognises a hand-drawn straight line, ellipse or rectangle in [length]
/// packed samples (x, y, pressure, time ms: four floats each, as in
/// `Stroke`) and
/// returns the clean shape as new samples in the same layout, or null if
/// it looks like none of them or is smaller than [minSize] across.
///
/// The clean shape is sampled every [step] units at constant [pressure],
/// with times spread over the drawing's duration, so speed thinning sees
/// the same pace as the hand-drawn stroke.
// shortcut: ellipses and rectangles are axis-aligned only, and there are
// no triangles or arrows; add a rotated fit if tilted shapes fail to snap.
Float32List? snapShape(
  Float32List data,
  int length, {
  required double minSize,
  required double step,
  required double pressure,
}) {
  if (length < 3) return null;
  double x(int i) => data[i * 4];
  double y(int i) => data[i * 4 + 1];

  var l = x(0), r = x(0), t = y(0), b = y(0);
  var path = 0.0;
  for (var i = 1; i < length; i++) {
    l = math.min(l, x(i));
    r = math.max(r, x(i));
    t = math.min(t, y(i));
    b = math.max(b, y(i));
    path += _dist(x(i - 1), y(i - 1), x(i), y(i));
  }
  final w = r - l;
  final h = b - t;
  if (math.sqrt(w * w + h * h) < minSize) return null;
  final duration = data[(length - 1) * 4 + 3].toDouble();
  final (x0, y0) = (x(0), y(0));
  final (xn, yn) = (x(length - 1), y(length - 1));
  final chord = _dist(x0, y0, xn, yn);

  // Line: never far from the straight line between its ends, and never
  // doubling back along it. Path length would be a worse test: pen jitter
  // inflates it.
  if (chord > minSize) {
    final ux = (xn - x0) / chord;
    final uy = (yn - y0) / chord;
    var dev = 0.0;
    var ahead = 0.0;
    var back = 0.0;
    for (var i = 1; i < length; i++) {
      final along = (x(i) - x0) * ux + (y(i) - y0) * uy;
      final across = (x(i) - x0) * uy - (y(i) - y0) * ux;
      dev = math.max(dev, across.abs());
      ahead = math.max(ahead, along);
      back = math.max(back, ahead - along);
    }
    if (dev <= 0.08 * chord && back <= 0.1 * chord) {
      final n = math.max(2, (chord / step).ceil() + 1);
      return _pack(
        [
          for (var i = 0; i < n; i++)
            (x0 + (xn - x0) * i / (n - 1), y0 + (yn - y0) * i / (n - 1)),
        ],
        pressure,
        duration,
      );
    }
  }

  // Ellipse or rectangle: closed (ends meet), and not a flat scribble.
  if (chord > 0.2 * path || math.min(w, h) < 0.15 * math.max(w, h)) {
    return null;
  }
  final cx = (l + r) / 2;
  final cy = (t + b) / 2;
  final rx = w / 2;
  final ry = h / 2;
  // Mean misfit, relative to the shape's radius.
  var ellipseErr = 0.0;
  var rectErr = 0.0;
  for (var i = 0; i < length; i++) {
    final dx = (x(i) - cx) / rx;
    final dy = (y(i) - cy) / ry;
    ellipseErr += (math.sqrt(dx * dx + dy * dy) - 1).abs();
    final edge = math.min(
      math.min(x(i) - l, r - x(i)),
      math.min(y(i) - t, b - y(i)),
    );
    rectErr += edge / math.min(rx, ry);
  }
  ellipseErr /= length;
  rectErr /= length;
  if (math.min(ellipseErr, rectErr) > 0.12) return null;

  if (ellipseErr <= rectErr) {
    // Start where the pen started, so the stroke's ends meet there.
    final a0 = math.atan2((y0 - cy) / ry, (x0 - cx) / rx);
    final perimeter =
        math.pi * (3 * (rx + ry) - math.sqrt((3 * rx + ry) * (rx + 3 * ry)));
    final n = math.max(24, (perimeter / step).ceil());
    return _pack(
      [
        for (var i = 0; i <= n; i++)
          (
            cx + rx * math.cos(a0 + 2 * math.pi * i / n),
            cy + ry * math.sin(a0 + 2 * math.pi * i / n),
          ),
      ],
      pressure,
      duration,
    );
  }

  // Rectangle: from the corner nearest the start, round and back.
  final corners = [(l, t), (r, t), (r, b), (l, b)];
  var first = 0;
  for (var k = 1; k < 4; k++) {
    final (ax, ay) = corners[k];
    final (bx, by) = corners[first];
    if (_dist(ax, ay, x0, y0) < _dist(bx, by, x0, y0)) first = k;
  }
  final points = <(double, double)>[];
  for (var k = 0; k < 4; k++) {
    final (ax, ay) = corners[(first + k) % 4];
    final (bx, by) = corners[(first + k + 1) % 4];
    final n = math.max(1, (_dist(ax, ay, bx, by) / step).ceil());
    for (var i = 0; i < n; i++) {
      points.add((ax + (bx - ax) * i / n, ay + (by - ay) * i / n));
    }
  }
  points.add(corners[first]);
  return _pack(points, pressure, duration);
}

Float32List _pack(
  List<(double, double)> points,
  double pressure,
  double duration,
) {
  final out = Float32List(points.length * 4);
  for (final (i, (px, py)) in points.indexed) {
    out
      ..[i * 4] = px
      ..[i * 4 + 1] = py
      ..[i * 4 + 2] = pressure
      ..[i * 4 + 3] = duration * i / (points.length - 1);
  }
  return out;
}

double _dist(double ax, double ay, double bx, double by) {
  final dx = bx - ax;
  final dy = by - ay;
  return math.sqrt(dx * dx + dy * dy);
}
