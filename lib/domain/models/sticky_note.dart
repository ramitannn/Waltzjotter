part of 'canvas_object.dart';

/// A coloured square note with text on it.
final class StickyNote extends BoxedObject {
  StickyNote({required super.box, this.text = '', this.color = 0xFFFFE58A});

  final String text;

  /// Paper colour, ARGB.
  final int color;

  StickyNote copyWith({String? text, int? color}) =>
      StickyNote(box: box, text: text ?? this.text, color: color ?? this.color);

  @override
  StickyNote transformed(Similarity t) =>
      StickyNote(box: box.transformed(t), text: text, color: color);

  @override
  StickyNote withBox(Box box) => StickyNote(box: box, text: text, color: color);
}
