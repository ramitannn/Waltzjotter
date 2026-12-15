import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/painting/brush_shaders.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// Where page coordinates land in the render target's device pixels:
/// `device = page * scale + (dx, dy)`. Brush shaders need it so their
/// grain stays fixed to the page.
typedef PageMap = ({double scale, double dx, double dy});

/// Draws [s] in page coordinates (the canvas is already transformed to
/// the page) as one smoothed, filled outline. [map] describes that same
/// transform in device pixels. [tip] extends the stroke towards where the
/// pen is heading. [dark] paints for dark paper (see [inkColor]).
void paintStroke(
  Canvas canvas,
  Stroke s,
  PageMap map, {
  ({double x, double y})? tip,
  bool dark = false,
}) {
  final path = tip == null && s.isSealed
      ? _cachedPath(s)
      : _outlinePath(s.outline(tip: tip));
  final color = inkColor(s.color, dark: dark);
  switch (s.brush) {
    case StrokeBrush.pen:
      canvas.drawPath(path, Paint()..color = color);
    case StrokeBrush.marker:
      // Ink bleeding into the paper: a soft halo under a slightly
      // translucent core, so overlapping marker strokes build up. No halo
      // on dark paper: light ink bleeding into dark reads as a glow.
      if (!dark) {
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: color.a * 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, s.maxWidth * 0.12),
        );
      }
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.9));
    case StrokeBrush.highlighter:
      // Multiply tints the paper and leaves dark ink dark. On the live
      // layer there is nothing under it to multiply, so it shows as a
      // plain tint until committed. On dark paper multiply would vanish;
      // screen tints it and leaves light ink light.
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.45)
          ..blendMode = dark ? BlendMode.screen : BlendMode.multiply,
      );
    case StrokeBrush.pencil:
      final alpha = 0.6 + 0.4 * s.averagePressure;
      final grain = _grain(
        map,
        color,
        alpha,
        grainSize: 0.7,
        tooth: 0.42,
        contrast: 0.2,
        floor: 0.45,
        coarse: 0.15,
      );
      canvas.drawPath(
        path,
        grain == null
            ? (Paint()
                ..color = pencilShade(
                  color,
                  dark ? AppColors.darkCanvas : AppColors.canvas,
                  s.averagePressure,
                ))
            : (Paint()..shader = grain),
      );
    case StrokeBrush.crayon:
      final grain = _grain(
        map,
        color,
        0.95,
        grainSize: 1.4,
        tooth: 0.3,
        contrast: 0.08,
        floor: 0.1,
        coarse: 0.35,
      );
      canvas.drawPath(
        path,
        grain == null
            ? (Paint()..color = color.withValues(alpha: 0.85))
            : (Paint()..shader = grain),
      );
  }
}

/// How stored ink colour [argb] shows on the page. On [dark] paper,
/// near-black ink shows near-white so it stays readable. The stored
/// colour never changes, and export always paints on light paper.
Color inkColor(int argb, {bool dark = false}) {
  final c = Color(argb);
  if (!dark || c.computeLuminance() > 0.05) return c;
  return const Color(0xFFF2F2F7).withValues(alpha: c.a);
}

/// The grain shader set up for one draw, or null if unavailable.
ui.FragmentShader? _grain(
  PageMap map,
  Color color,
  double alpha, {
  required double grainSize,
  required double tooth,
  required double contrast,
  required double floor,
  required double coarse,
}) {
  final shader = BrushShaders.grain;
  if (shader == null) return null;
  shader
    ..setFloat(0, color.r)
    ..setFloat(1, color.g)
    ..setFloat(2, color.b)
    ..setFloat(3, color.a * alpha)
    ..setFloat(4, map.scale)
    ..setFloat(5, map.dx)
    ..setFloat(6, map.dy)
    ..setFloat(7, grainSize)
    ..setFloat(8, tooth)
    ..setFloat(9, contrast)
    ..setFloat(10, floor)
    ..setFloat(11, coarse);
  return shader;
}

/// Finished strokes keep their path, so a raster retake doesn't rebuild
/// hundreds of curves per stroke. Keyed with the stroke's corner because
/// `translate` moves the outline in place.
final Expando<(Path, double, double)> _paths = Expando();

Path _cachedPath(Stroke s) {
  final b = s.sampleBounds;
  final hit = _paths[s];
  if (hit != null && hit.$2 == b.left && hit.$3 == b.top) return hit.$1;
  final path = _outlinePath(s.outline());
  _paths[s] = (path, b.left, b.top);
  return path;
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
