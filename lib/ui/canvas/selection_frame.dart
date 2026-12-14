import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/ui/canvas/painting/object_painting.dart';

/// Handles on the selection frame.
enum FrameHandle { resize, rotate }

/// Screen pixels from the frame's top edge to the rotate handle.
const double kRotateHandleGap = 28;

/// The selection's frame in page coordinates: a single boxed object's own
/// (rotated) box, otherwise the axis-aligned bounds of everything.
Box selectionFrame(List<CanvasObject> objects) {
  if (objects.length == 1) return frameOf(objects.single);
  var b = objects.first.bounds;
  for (final o in objects.skip(1)) {
    b = b.union(o.bounds);
  }
  return Box(x: b.left, y: b.top, width: b.width, height: b.height);
}

/// Frame corners on screen, clockwise from the top-left.
List<Offset> frameCorners(Box f, Camera cam) {
  final c = math.cos(f.rotation);
  final s = math.sin(f.rotation);
  return [
    for (final (u, v) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)])
      () {
        final lx = u * f.width / 2;
        final ly = v * f.height / 2;
        final p = cam.toScreen(
          f.centreX + lx * c - ly * s,
          f.centreY + lx * s + ly * c,
        );
        return Offset(p.x, p.y);
      }(),
  ];
}

/// Where each handle sits on screen.
Offset handlePosition(FrameHandle h, Box f, Camera cam) {
  final corners = frameCorners(f, cam);
  return switch (h) {
    FrameHandle.resize => corners[2],
    FrameHandle.rotate =>
      (corners[0] + corners[1]) / 2 +
          Offset(math.sin(f.rotation), -math.cos(f.rotation)) *
              kRotateHandleGap,
  };
}

/// The handle within [reach] screen pixels of [screen], if any.
FrameHandle? handleAt(Offset screen, Box f, Camera cam, double reach) {
  for (final h in FrameHandle.values) {
    if ((handlePosition(h, f, cam) - screen).distance <= reach) return h;
  }
  return null;
}

/// Copies of [objects] with the frame's bottom-right corner dragged to
/// page point [p]. One boxed object resizes its own box (images keep their
/// aspect, lines and text only change width; text height follows its
/// layout). Anything else scales uniformly about the top-left corner.
List<CanvasObject> resizedCopies(List<CanvasObject> objects, Offset p) {
  if (objects case [final BoxedObject b]) {
    final line =
        b is ShapeObj &&
        (b.kind == ShapeKind.line || b.kind == ShapeKind.arrow);
    final box = b.box.resizeCorner(
      p.dx,
      p.dy,
      keepAspect: b is ImageObj,
      keepHeight: line || b is TextBlock,
    );
    final copy = b.withBox(box);
    return [if (copy is TextBlock) fitText(copy) else copy];
  }
  final f = selectionFrame(objects);
  final w = math.max(f.width, 1e-6);
  final h = math.max(f.height, 1e-6);
  final k = ((p.dx - f.x) * w + (p.dy - f.y) * h) / (w * w + h * h);
  final t = Similarity.about(f.x, f.y, scale: math.max(k, 0.05));
  return [for (final o in objects) o.transformed(t)];
}

/// Copies of [objects] turned about the frame centre by the angle the
/// pointer swept from page point [from] to [to].
List<CanvasObject> rotatedCopies(
  List<CanvasObject> objects,
  Offset from,
  Offset to,
) {
  final f = selectionFrame(objects);
  final c = Offset(f.centreX, f.centreY);
  final turn = (to - c).direction - (from - c).direction;
  final t = Similarity.about(c.dx, c.dy, rotation: turn);
  return [for (final o in objects) o.transformed(t)];
}
