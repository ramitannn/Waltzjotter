part of 'canvas_object.dart';

/// An object framed by a [Box]: text, sticky notes, shapes and images.
sealed class BoxedObject extends CanvasObject {
  BoxedObject({required this.box});

  /// Mutable only so [translate] can move it in place.
  Box box;

  @override
  Bounds get bounds => box.bounds;

  @override
  void translate(double dx, double dy) => box = box.translate(dx, dy);

  /// A copy in a new frame; this object is unchanged.
  BoxedObject withBox(Box box);
}
