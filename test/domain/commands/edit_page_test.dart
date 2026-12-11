import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/commands/command_stack.dart';
import 'package:waltzjotter/domain/commands/edit_page.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

StickyNote note(double x) =>
    StickyNote(box: Box(x: x, y: 0, width: 10, height: 10));

void main() {
  group('EditPage', () {
    late PageContent page;
    late StickyNote a;
    late StickyNote b;
    late StickyNote c;
    late CommandStack stack;

    setUp(() {
      a = note(0);
      b = note(20);
      c = note(40);
      page = PageContent([a, b, c]);
      stack = CommandStack();
    });

    test('add puts objects on top, undo takes them off', () {
      final d = note(60);
      final e = note(80);
      stack.execute(EditPage.add(page, [d, e]));
      expect(page.objects, [a, b, c, d, e]);
      stack.undo();
      expect(page.objects, [a, b, c]);
    });

    test('remove restores the exact stacking order on undo', () {
      stack.execute(EditPage.remove(page, [c, a]));
      expect(page.objects, [b]);
      stack.undo();
      expect(page.objects, [a, b, c]);
      stack.redo();
      expect(page.objects, [b]);
    });

    test('remove matches by identity, not equal fields', () {
      final twin = note(20);
      final cmd = EditPage.remove(page, [twin]);
      expect(cmd.isEmpty, isTrue);
    });

    test('clear empties the page and undo restores it', () {
      stack.execute(EditPage.clear(page));
      expect(page.objects, isEmpty);
      stack.undo();
      expect(page.objects, [a, b, c]);
    });

    test('replace restyles in place', () {
      final yellow = b.copyWith(color: 0xFFFFF000);
      stack.execute(EditPage.replace(page, {b: yellow}));
      expect(page.objects, [a, yellow, c]);
      stack.undo();
      expect(page.objects, [a, b, c]);
    });

    test('transform swaps in copies and undo brings back the originals', () {
      stack.execute(
        EditPage.transform(page, [a, c], Similarity(dx: 5, scale: 2)),
      );
      final moved = page.objects;
      expect(moved[1], same(b));
      expect(moved[0], isNot(same(a)));
      expect((moved[0] as StickyNote).box.width, 20);
      expect((moved[2] as StickyNote).box.width, 20);
      stack.undo();
      expect(page.objects, [a, b, c]);
      expect(a.box.width, 10);
    });

    test('applied ops replay identically after undo and redo', () {
      final s = Stroke(
        brush: StrokeBrush.pen,
        color: 0,
        minWidth: 1,
        maxWidth: 1,
        unit: 1,
      )..seal();
      stack
        ..execute(EditPage.add(page, [s]))
        ..execute(EditPage.remove(page, [b]))
        ..undo()
        ..undo()
        ..redo()
        ..redo();
      expect(page.objects, [a, c, s]);
    });
  });
}
