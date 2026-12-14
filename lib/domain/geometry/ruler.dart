import 'dart:math' as math;

import 'package:waltzjotter/domain/geometry/camera.dart' show Point2;

/// A straight edge in screen coordinates: a long bar centred on ([x], [y])
/// and turned by [angle] radians. It stays put while the page pans and
/// zooms. Strokes that start near either long edge snap to it.
final class Ruler {
  const Ruler({required this.x, required this.y, this.angle = 0});

  /// Long enough to run off any window.
  static const double length = 4000;
  static const double width = 72;

  /// Angles within this of a multiple of [_angleStep] snap to it.
  static const double _angleStep = math.pi / 12;
  static const double _angleSnap = 2 * math.pi / 180;

  final double x;
  final double y;
  final double angle;

  /// Distance from the centre along the ruler.
  double along(double px, double py) =>
      (px - x) * math.cos(angle) + (py - y) * math.sin(angle);

  /// Signed distance from the centre line, across the ruler.
  double across(double px, double py) =>
      -(px - x) * math.sin(angle) + (py - y) * math.cos(angle);

  bool contains(double px, double py) =>
      along(px, py).abs() <= length / 2 && across(px, py).abs() <= width / 2;

  /// The edge a stroke starting at ([px], [py]) snaps to: -1 or 1, or null
  /// when the point is more than [reach] outside the ruler.
  int? edgeNear(double px, double py, double reach) {
    if (along(px, py).abs() > length / 2) return null;
    final a = across(px, py);
    if (a.abs() > width / 2 + reach) return null;
    return a < 0 ? -1 : 1;
  }

  /// ([px], [py]) moved onto [edge], [gap] outside it, so ink of half
  /// width [gap] runs along the edge without going under the ruler.
  Point2 snap(double px, double py, int edge, double gap) {
    final t = along(px, py);
    final d = edge * (width / 2 + gap);
    final c = math.cos(angle);
    final s = math.sin(angle);
    return (x: x + t * c - d * s, y: y + t * s + d * c);
  }

  /// This ruler after a drag that moved point [from] to [to] and turned by
  /// [turn] radians about it. The angle snaps to 15 degree steps.
  Ruler transformed(Point2 from, Point2 to, double turn) {
    final c = math.cos(turn);
    final s = math.sin(turn);
    final dx = x - from.x;
    final dy = y - from.y;
    return Ruler(
      x: to.x + dx * c - dy * s,
      y: to.y + dx * s + dy * c,
      angle: _snapAngle(angle + turn),
    );
  }

  /// The angle in whole degrees, 0 to 179: a ruler has no direction.
  int get degrees => ((angle * 180 / math.pi).round() % 180 + 180) % 180;

  static double _snapAngle(double a) {
    final nearest = (a / _angleStep).roundToDouble() * _angleStep;
    return (a - nearest).abs() < _angleSnap ? nearest : a;
  }
}
