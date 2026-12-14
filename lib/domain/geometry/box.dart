import 'dart:math' as math;

import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';

/// A rectangle rotated about its centre: the frame of a text block, sticky
/// note, shape or image. Immutable.
final class Box {
  const Box({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.rotation = 0,
  });

  /// Top-left corner before rotation, in page coordinates.
  final double x;
  final double y;
  final double width;
  final double height;

  /// Radians about the centre, clockwise on screen.
  final double rotation;

  double get centreX => x + width / 2;
  double get centreY => y + height / 2;

  /// Axis-aligned bounds of the rotated rectangle.
  Bounds get bounds {
    final c = math.cos(rotation).abs();
    final s = math.sin(rotation).abs();
    final hw = (width * c + height * s) / 2;
    final hh = (width * s + height * c) / 2;
    return Bounds(centreX - hw, centreY - hh, centreX + hw, centreY + hh);
  }

  /// Whether page point ([px], [py]) is inside, allowing [slop] around.
  bool contains(double px, double py, [double slop = 0]) {
    final c = math.cos(rotation);
    final s = math.sin(rotation);
    final dx = px - centreX;
    final dy = py - centreY;
    // Into the box's own frame: rotate back by its rotation.
    final lx = dx * c + dy * s;
    final ly = -dx * s + dy * c;
    return lx.abs() <= width / 2 + slop && ly.abs() <= height / 2 + slop;
  }

  /// This box with its bottom-right corner dragged to page point
  /// ([px], [py]) and its top-left corner fixed, in its own rotated frame.
  /// [keepAspect] scales uniformly; [keepHeight] changes only the width
  /// (lines). Never smaller than [minSize].
  Box resizeCorner(
    double px,
    double py, {
    bool keepAspect = false,
    bool keepHeight = false,
    double minSize = 8,
  }) {
    final c = math.cos(rotation);
    final s = math.sin(rotation);
    // Fixed top-left corner in page coordinates.
    final ox = centreX - (width / 2) * c + (height / 2) * s;
    final oy = centreY - (width / 2) * s - (height / 2) * c;
    final lx = (px - ox) * c + (py - oy) * s;
    final ly = -(px - ox) * s + (py - oy) * c;
    var w = math.max(minSize, lx);
    var h = keepHeight ? height : math.max(minSize, ly);
    if (keepAspect && width > 0 && height > 0) {
      final k = math.max(w / width, h / height);
      w = width * k;
      h = height * k;
    }
    final cx = ox + (w / 2) * c - (h / 2) * s;
    final cy = oy + (w / 2) * s + (h / 2) * c;
    return Box(
      x: cx - w / 2,
      y: cy - h / 2,
      width: w,
      height: h,
      rotation: rotation,
    );
  }

  Box withHeight(double h) => Box(
    x: x,
    y: centreY - h / 2,
    width: width,
    height: h,
    rotation: rotation,
  );

  Box translate(double dx, double dy) => Box(
    x: x + dx,
    y: y + dy,
    width: width,
    height: height,
    rotation: rotation,
  );

  Box transformed(Similarity t) {
    final c = t.apply(centreX, centreY);
    final w = width * t.scale;
    final h = height * t.scale;
    return Box(
      x: c.x - w / 2,
      y: c.y - h / 2,
      width: w,
      height: h,
      rotation: rotation + t.rotation,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Box &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.rotation == rotation;

  @override
  int get hashCode => Object.hash(x, y, width, height, rotation);

  @override
  String toString() => 'Box($x, $y, ${width}x$height, $rotation rad)';
}
