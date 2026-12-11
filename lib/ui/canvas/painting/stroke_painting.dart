import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// One fill colour per stroke. Pencil shade follows the stroke's average
/// pressure; per-point shading returns with brush shaders in step 4.
Color strokeFill(Stroke s) => switch (s.brush) {
  StrokeBrush.pen => Color(s.color),
  StrokeBrush.pencil => pencilShade(
    Color(s.color),
    AppColors.canvas,
    s.averagePressure,
  ),
};

/// Draws [s] in page coordinates as one smoothed, filled outline (no
/// per-segment joins). [tip] extends it towards where the pen is heading.
void paintStroke(Canvas canvas, Stroke s, {({double x, double y})? tip}) {
  canvas.drawPath(
    _outlinePath(s.outline(tip: tip)),
    Paint()
      ..color = strokeFill(s)
      ..isAntiAlias = true,
  );
}

/// Closed path through the outline using quadratic curves between
/// midpoints, which rounds off the polygon corners.
Path _outlinePath(Float32List o) {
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

extension BoundsRect on Bounds {
  Rect get rect => Rect.fromLTRB(left, top, right, bottom);
}
