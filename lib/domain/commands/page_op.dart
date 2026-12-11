import 'package:waltzjotter/domain/models/canvas_object.dart';

/// One edit to a page's object list at [index]: insert [after], remove
/// [before], or replace [before] with [after].
final class PageOp {
  const PageOp.insert(this.index, CanvasObject object)
    : before = null,
      after = object;

  const PageOp.remove(this.index, CanvasObject object)
    : before = object,
      after = null;

  const PageOp.replace(
    this.index,
    CanvasObject this.before,
    CanvasObject this.after,
  );

  final int index;
  final CanvasObject? before;
  final CanvasObject? after;

  void apply(List<CanvasObject> list) => _swap(list, before, after);

  void revert(List<CanvasObject> list) => _swap(list, after, before);

  void _swap(List<CanvasObject> list, CanvasObject? from, CanvasObject? to) {
    if (from == null) {
      list.insert(index, to!);
    } else if (to == null) {
      list.removeAt(index);
    } else {
      list[index] = to;
    }
  }
}
