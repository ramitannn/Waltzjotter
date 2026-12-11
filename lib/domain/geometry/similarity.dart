import 'dart:math' as math;

/// Uniform scale, rotation and translation:
/// `p' = scale * R(rotation) * p + (dx, dy)`.
///
/// Keeps shapes undistorted, so a stroke's widths and a box's rotation
/// stay meaningful after a transform. Rotation is in radians, clockwise on
/// screen (y points down).
final class Similarity {
  Similarity({this.scale = 1, this.rotation = 0, this.dx = 0, this.dy = 0})
    : _a = scale * math.cos(rotation),
      _b = scale * math.sin(rotation);

  /// Scales and rotates about the point ([cx], [cy]), which stays put.
  factory Similarity.about(
    double cx,
    double cy, {
    double scale = 1,
    double rotation = 0,
  }) {
    final a = scale * math.cos(rotation);
    final b = scale * math.sin(rotation);
    return Similarity(
      scale: scale,
      rotation: rotation,
      dx: cx - (a * cx - b * cy),
      dy: cy - (b * cx + a * cy),
    );
  }

  final double scale;
  final double rotation;
  final double dx;
  final double dy;

  final double _a;
  final double _b;

  ({double x, double y}) apply(double x, double y) =>
      (x: _a * x - _b * y + dx, y: _b * x + _a * y + dy);
}
