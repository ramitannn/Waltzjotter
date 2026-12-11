/// Axis-aligned rectangle in page coordinates. Immutable.
final class Bounds {
  const Bounds(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;

  /// True if the two share any area. Touching edges do not count.
  bool overlaps(Bounds o) =>
      left < o.right && o.left < right && top < o.bottom && o.top < bottom;

  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;

  Bounds inflate(double d) => Bounds(left - d, top - d, right + d, bottom + d);

  Bounds union(Bounds o) => Bounds(
    left < o.left ? left : o.left,
    top < o.top ? top : o.top,
    right > o.right ? right : o.right,
    bottom > o.bottom ? bottom : o.bottom,
  );

  Bounds translate(double dx, double dy) =>
      Bounds(left + dx, top + dy, right + dx, bottom + dy);

  @override
  bool operator ==(Object other) =>
      other is Bounds &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'Bounds($left, $top, $right, $bottom)';
}
