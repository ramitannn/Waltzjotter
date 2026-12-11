import 'dart:typed_data';

/// Even-odd test: is ([x], [y]) inside the closed polygon [poly], given as
/// flat coordinates `[x0, y0, x1, y1, ...]`?
bool pointInPolygon(List<double> poly, double x, double y) {
  final n = poly.length ~/ 2;
  var inside = false;
  for (var i = 0, j = n - 1; i < n; j = i++) {
    final xi = poly[i * 2];
    final yi = poly[i * 2 + 1];
    final xj = poly[j * 2];
    final yj = poly[j * 2 + 1];
    if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}

/// Fraction (0..1) of the [length] packed samples in [data] (x, y first in
/// each group of [stride]) that lie inside [poly].
double fractionInside(
  Float32List data,
  int length,
  int stride,
  List<double> poly,
) {
  if (length == 0 || poly.length < 6) return 0;
  var count = 0;
  for (var i = 0; i < length; i++) {
    if (pointInPolygon(poly, data[i * stride], data[i * stride + 1])) count++;
  }
  return count / length;
}
