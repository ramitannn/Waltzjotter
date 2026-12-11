import 'package:waltzjotter/domain/commands/command.dart';
import 'package:waltzjotter/domain/commands/page_op.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';

/// An ordered list of [PageOp]s, replayed forwards to apply and backwards
/// to revert, so stacking order is restored exactly.
///
/// Covers every edit that adds, removes or swaps objects: drawing, delete,
/// erase (removes plus the pieces it leaves), clear, style changes and
/// transforms.
final class EditPage implements Command {
  EditPage(this.page, this.ops);

  /// Puts [objects] on top, in order.
  factory EditPage.add(PageContent page, Iterable<CanvasObject> objects) {
    var i = page.objects.length;
    return EditPage(page, [for (final o in objects) PageOp.insert(i++, o)]);
  }

  /// Removes [objects], wherever they are in the stack.
  factory EditPage.remove(PageContent page, Iterable<CanvasObject> objects) {
    final gone = Set<CanvasObject>.identity()..addAll(objects);
    final list = page.objects;
    // From the top, so each index is still valid when its op runs.
    return EditPage(page, [
      for (var i = list.length - 1; i >= 0; i--)
        if (gone.contains(list[i])) PageOp.remove(i, list[i]),
    ]);
  }

  /// Removes everything.
  factory EditPage.clear(PageContent page) =>
      EditPage.remove(page, page.objects);

  /// Swaps each key for its value in place, keeping stacking order. Used
  /// for style changes and transforms.
  factory EditPage.replace(
    PageContent page,
    Map<CanvasObject, CanvasObject> changes,
  ) {
    final list = page.objects;
    return EditPage(page, [
      for (var i = 0; i < list.length; i++)
        if (changes[list[i]] case final after?)
          PageOp.replace(i, list[i], after),
    ]);
  }

  /// Replaces [objects] with transformed copies.
  factory EditPage.transform(
    PageContent page,
    Iterable<CanvasObject> objects,
    Similarity t,
  ) => EditPage.replace(page, {for (final o in objects) o: o.transformed(t)});

  final PageContent page;
  final List<PageOp> ops;

  bool get isEmpty => ops.isEmpty;

  @override
  void apply() {
    for (final op in ops) {
      op.apply(page.objects);
    }
  }

  @override
  void revert() {
    for (final op in ops.reversed) {
      op.revert(page.objects);
    }
  }
}
