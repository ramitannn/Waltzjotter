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
