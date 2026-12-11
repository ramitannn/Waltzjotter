/// A point in either screen or page coordinates.
typedef Point2 = ({double x, double y});

/// View onto an infinite page: `screen = page * scale + (x, y)`.
///
/// Immutable; every operation returns a new camera. No rotation, so a plain
/// offset and scale is the whole transform.
final class Camera {
  const Camera({this.x = 0, this.y = 0, this.scale = 1});

  static const double minScale = 0.1;
  static const double maxScale = 8;

  /// Screen position of the page origin.
  final double x;
  final double y;

  /// Screen pixels per page unit.
  final double scale;

  Point2 toPage(double sx, double sy) =>
      (x: (sx - x) / scale, y: (sy - y) / scale);

  Point2 toScreen(double px, double py) =>
      (x: px * scale + x, y: py * scale + y);

  Camera panBy(double dx, double dy) =>
      Camera(x: x + dx, y: y + dy, scale: scale);

  /// Multiplies the scale by [factor] (clamped to the zoom range), keeping
  /// the page point under screen point ([fx], [fy]) fixed.
  Camera zoomAt(double fx, double fy, double factor) {
    final next = (scale * factor).clamp(minScale, maxScale);
    final k = next / scale;
    return Camera(x: fx - (fx - x) * k, y: fy - (fy - y) * k, scale: next);
  }

  /// Sets the scale to [value], keeping screen point ([fx], [fy]) fixed.
  Camera zoomTo(double fx, double fy, double value) =>
      zoomAt(fx, fy, value / scale);

  @override
  bool operator ==(Object other) =>
      other is Camera && other.x == x && other.y == y && other.scale == scale;

  @override
  int get hashCode => Object.hash(x, y, scale);

  @override
  String toString() => 'Camera(x: $x, y: $y, scale: $scale)';
}
