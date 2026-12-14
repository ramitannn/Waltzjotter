part of 'canvas_object.dart';

/// Saved by name, so renaming a value breaks old pages.
enum ShapeKind {
  rectangle,
  ellipse,

  /// From the middle of the box's left edge to the middle of its right
  /// edge; the box's rotation sets the angle.
  line,

  /// A [line] with a head at the right end.
  arrow,
}

/// A geometric shape or line.
final class ShapeObj extends BoxedObject {
  ShapeObj({
    required super.box,
    required this.kind,
    this.strokeColor = 0xFF1C1C1E,
    this.strokeWidth = 2,
    this.fillColor,
  });

  final ShapeKind kind;

  /// ARGB.
  final int strokeColor;

  /// Page units.
  final double strokeWidth;

  /// ARGB, or null for no fill.
  final int? fillColor;

  ShapeObj copyWith({int? strokeColor, double? strokeWidth}) => ShapeObj(
    box: box,
    kind: kind,
    strokeColor: strokeColor ?? this.strokeColor,
    strokeWidth: strokeWidth ?? this.strokeWidth,
    fillColor: fillColor,
  );

  /// [color] null removes the fill.
  ShapeObj withFill(int? color) => ShapeObj(
    box: box,
    kind: kind,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    fillColor: color,
  );

  @override
  Bounds get bounds => box.bounds.inflate(strokeWidth / 2);

  @override
  ShapeObj transformed(Similarity t) => ShapeObj(
    box: box.transformed(t),
    kind: kind,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth * t.scale,
    fillColor: fillColor,
  );

  @override
  ShapeObj withBox(Box box) => ShapeObj(
    box: box,
    kind: kind,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    fillColor: fillColor,
  );
}
