part of 'canvas_object.dart';

/// Typed text on the page. Layout (step 6) decides the height; [box] keeps
/// the last laid-out size so bounds work without a layout pass.
final class TextBlock extends BoxedObject {
  TextBlock({
    required super.box,
    required this.text,
    this.color = 0xFF1C1C1E,
    this.fontSize = 18,
  });

  final String text;

  /// ARGB.
  final int color;

  /// Page units.
  final double fontSize;

  TextBlock copyWith({String? text, int? color, double? fontSize}) => TextBlock(
    box: box,
    text: text ?? this.text,
    color: color ?? this.color,
    fontSize: fontSize ?? this.fontSize,
  );

  @override
  TextBlock transformed(Similarity t) => TextBlock(
    box: box.transformed(t),
    text: text,
    color: color,
    fontSize: fontSize * t.scale,
  );

  @override
  TextBlock withBox(Box box) =>
      TextBlock(box: box, text: text, color: color, fontSize: fontSize);
}
