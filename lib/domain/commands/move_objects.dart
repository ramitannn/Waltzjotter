import 'package:waltzjotter/domain/commands/command.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';

/// Moves objects in place by a page-space offset. In place, so selections
/// keep pointing at the same objects across undo and redo.
final class MoveObjects implements Command {
  MoveObjects(Iterable<CanvasObject> objects, this.dx, this.dy)
    : objects = List.unmodifiable(objects);

  final List<CanvasObject> objects;
  final double dx;
  final double dy;

  @override
  void apply() => _shift(dx, dy);

  @override
  void revert() => _shift(-dx, -dy);

  void _shift(double x, double y) {
    for (final o in objects) {
      o.translate(x, y);
    }
  }
}
