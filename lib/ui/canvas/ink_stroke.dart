import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/stroke_outline.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// One ink stroke in page coordinates. Replaced by the domain `Stroke`
/// model in step 3.
class InkStroke {
  InkStroke({
    required this.tool,
    required this.color,
    required this.minWidth,
    required this.maxWidth,
    required this.unit,
  });

  final InkTool tool;
  final Color color;

  /// Widths in page units.
  final double minWidth;
  final double maxWidth;

  /// Page units per screen pixel when the stroke was drawn (1 / zoom).
  /// Scales pixel-based tolerances such as smoothing and prediction.
  final double unit;

  final List<Offset> points = [];
  final List<double> pressures = [];
  final List<Duration> times = [];
  Rect bounds = Rect.zero;

  double _pressureSum = 0;

  void add(Offset p, double pressure, Duration t) {
    bounds = points.isEmpty
        ? Rect.fromCircle(center: p, radius: 0)
        : bounds.expandToInclude(Rect.fromCircle(center: p, radius: 0));
    points.add(p);
    pressures.add(pressure);
    times.add(t);
    _pressureSum += pressure;
  }

  double widthAt(int i) => InkWidths.at(minWidth, maxWidth, pressures[i]);

  /// One fill colour per stroke. Pencil shade follows the stroke's average
  /// pressure; per-point shading returns with brush shaders in step 4.
  Color get fillColor => tool == InkTool.pencil
      ? pencilShade(color, AppColors.canvas, _pressureSum / points.length)
      : color;

  /// True if the stroke passes within [radius] of [p], allowing for width.
  /// Tests segments, not just samples, so fast sparse strokes still hit.
  bool hit(Offset p, double radius) {
    final reach = radius + maxWidth / 2;
    if (!bounds.inflate(reach).contains(p)) return false;
    if (points.length == 1) {
      return (points[0] - p).distance <= radius + widthAt(0) / 2;
    }
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final ab = points[i] - a;
      final len2 = ab.distanceSquared;
      final t = len2 == 0
          ? 0.0
          : (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2).clamp(
              0.0,
              1.0,
            );
      final closest = a + ab * t;
      final width = widthAt(i - 1) + (widthAt(i) - widthAt(i - 1)) * t;
      if ((closest - p).distance <= radius + width / 2) return true;
    }
    return false;
  }

  /// Linear extrapolation from the velocity over the last few samples,
  /// capped at [maxScreenPx] screen pixels.
  Offset? predictTip(Duration lookAhead, double maxScreenPx) {
    final n = points.length;
    if (n < 3) return null;
    final a = n - 3;
    final dtUs = (times[n - 1] - times[a]).inMicroseconds;
    if (dtUs <= 0) return null;
    final velocity = (points[n - 1] - points[a]) / dtUs.toDouble();
    var ahead = velocity * lookAhead.inMicroseconds.toDouble();
    final cap = maxScreenPx * unit;
    if (ahead.distance > cap) ahead = ahead / ahead.distance * cap;
    return points[n - 1] + ahead;
  }

  Path? _sealedPath;

  /// Marks the stroke finished and caches its outline, so redraws (undo,
  /// erase, zoom settle) skip the outline maths.
  void seal() => _sealedPath = _buildPath(null);

  /// Draws the stroke as one smoothed, filled outline (no per-segment
  /// joins). [predicted] extends it towards where the pen is heading.
  void paint(Canvas canvas, {Offset? predicted}) {
    final sealed = _sealedPath;
    canvas.drawPath(
      predicted == null && sealed != null ? sealed : _buildPath(predicted),
      Paint()
        ..color = fillColor
        ..isAntiAlias = true,
    );
  }

  Path _buildPath(Offset? predicted) {
    final samples = <InkSample>[
      for (var i = 0; i < points.length; i++)
        (x: points[i].dx, y: points[i].dy, pressure: pressures[i]),
      if (predicted != null)
        (x: predicted.dx, y: predicted.dy, pressure: pressures.last),
    ];
    final outline = strokeOutline(
      samples,
      minWidth: minWidth,
      maxWidth: maxWidth,
      minDistance: 0.35 * unit,
    );
    return _outlinePath(outline);
  }
}

/// Closed path through the outline using quadratic curves between
/// midpoints, which rounds off the polygon corners.
Path _outlinePath(Float64List o) {
  final path = Path();
  final n = o.length ~/ 2;
  if (n < 3) return path;
  double x(int i) => o[(i % n) * 2];
  double y(int i) => o[(i % n) * 2 + 1];
  path.moveTo((x(n - 1) + x(0)) / 2, (y(n - 1) + y(0)) / 2);
  for (var i = 0; i < n; i++) {
    path.quadraticBezierTo(
      x(i),
      y(i),
      (x(i) + x(i + 1)) / 2,
      (y(i) + y(i + 1)) / 2,
    );
  }
  return path..close();
}
