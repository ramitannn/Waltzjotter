import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/ink_buffer.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// Draws a horizontal stroke from x = 0 to 100 at height [y], sampled every
/// 10 units, and returns it.
Stroke draw(InkBuffer ink, double y) {
  final s = Stroke(
    brush: StrokeBrush.pen,
    color: 0xFF000000,
    minWidth: 1,
    maxWidth: 2,
    unit: 1,
  );
  ink.begin(s, Offset(0, y), 0.5, Duration.zero);
  for (var i = 1; i <= 10; i++) {
    ink.extend(Offset(i * 10.0, y), 0.5, Duration(milliseconds: i * 7));
  }
  ink.commit();
  return s;
}

void erase(InkBuffer ink, EraserMode mode, List<Offset> points) {
  ink.beginErase(mode);
  for (final p in points) {
    ink.eraseAt(p, 3);
  }
  ink.endErase();
}

void main() {
  group('InkBuffer history', () {
    test('undo and redo a stroke', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      expect(ink.history.value, (undo: true, redo: false));
      ink.undo();
      expect(ink.strokes, isEmpty);
      expect(ink.history.value, (undo: false, redo: true));
      ink.redo();
      expect(ink.strokes, [a]);
      ink.dispose();
    });

    test('one erase gesture is one undo step and restores order', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      final b = draw(ink, 50);
      final c = draw(ink, 100);
      erase(ink, EraserMode.stroke, const [Offset(15, 100), Offset(15, 0)]);
      expect(ink.strokes, [b]);
      ink.undo();
      expect(ink.strokes, [a, b, c]);
      ink.redo();
      expect(ink.strokes, [b]);
      ink.dispose();
    });

    test('an erase that hits nothing adds no history', () {
      final ink = InkBuffer();
      draw(ink, 0);
      erase(ink, EraserMode.stroke, const [Offset(500, 500)]);
      ink.undo();
      expect(ink.strokes, isEmpty);
      ink.dispose();
    });

    test('clear is undoable', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      final b = draw(ink, 50);
      ink.clear();
      expect(ink.strokes, isEmpty);
      ink.undo();
      expect(ink.strokes, [a, b]);
      ink.dispose();
    });
  });

  group('partial eraser', () {
    test('splits a stroke in two, keeping its place in the stack', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      final b = draw(ink, 50);
      erase(ink, EraserMode.partial, const [Offset(50, 50)]);
      expect(ink.strokes, hasLength(3));
      expect(ink.strokes.first, a);
      final left = ink.strokes[1];
      final right = ink.strokes[2];
      expect(left.sampleBounds.right, lessThan(50));
      expect(right.sampleBounds.left, greaterThan(50));
      expect(left.color, b.color);
      ink.dispose();
    });

    test('a whole drag across pieces undoes in one step', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      erase(ink, EraserMode.partial, const [
        Offset(30, 0),
        Offset(60, 0),
        Offset(61, 0),
      ]);
      expect(ink.strokes.length, greaterThan(1));
      ink.undo();
      expect(ink.strokes, [a]);
      ink.redo();
      expect(ink.strokes.length, greaterThan(1));
      ink.dispose();
    });

    test('erasing a stroke end leaves one shorter piece', () {
      final ink = InkBuffer();
      draw(ink, 0);
      erase(ink, EraserMode.partial, const [Offset(0, 0)]);
      expect(ink.strokes, hasLength(1));
      expect(ink.strokes.single.sampleBounds.left, greaterThan(0));
      ink.dispose();
    });
  });

  group('lasso selection', () {
    /// Lassos a screen-space rectangle (identity camera in these tests).
    void lasso(InkBuffer ink, Rect r) {
      ink
        ..beginLasso(r.topLeft)
        ..extendLasso(r.topRight)
        ..extendLasso(r.bottomRight)
        ..extendLasso(r.bottomLeft)
        ..endLasso((p) => p);
    }

    test('selects strokes mostly inside the loop', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      draw(ink, 50);
      final c = draw(ink, 100);
      lasso(ink, const Rect.fromLTRB(-5, -5, 105, 10));
      expect(ink.live.selected, [a]);
      // Half of c's samples inside is enough.
      lasso(ink, const Rect.fromLTRB(-5, 95, 52, 105));
      expect(ink.live.selected, [c]);
      expect(ink.selectionBounds.value, isNotNull);
      ink.dispose();
    });

    test('a loop around nothing clears the selection', () {
      final ink = InkBuffer();
      draw(ink, 0);
      lasso(ink, const Rect.fromLTRB(-5, -5, 105, 10));
      lasso(ink, const Rect.fromLTRB(200, 200, 300, 300));
      expect(ink.hasSelection, isFalse);
      expect(ink.selectionBounds.value, isNull);
      ink.dispose();
    });

    test('move is one undoable step', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      lasso(ink, const Rect.fromLTRB(-5, -5, 105, 10));
      expect(ink.selectionContains(const Offset(50, 0), 0), isTrue);
      ink
        ..beginMove()
        ..moveSelection(const Offset(10, 30))
        ..moveSelection(const Offset(20, 40))
        ..endMove();
      expect((a.x(0), a.y(0)), (20, 40));
      expect(ink.selectionBounds.value!.top, closeTo(39, 1e-6));
      ink.undo();
      expect((a.x(0), a.y(0)), (0, 0));
      expect(ink.hasSelection, isFalse);
      ink.redo();
      expect((a.x(0), a.y(0)), (20, 40));
      ink.dispose();
    });

    test('delete removes the selection and undo restores order', () {
      final ink = InkBuffer();
      final a = draw(ink, 0);
      final b = draw(ink, 50);
      final c = draw(ink, 100);
      lasso(ink, const Rect.fromLTRB(-5, 45, 105, 105));
      expect(ink.live.selected, [b, c]);
      ink.deleteSelection();
      expect(ink.strokes, [a]);
      expect(ink.hasSelection, isFalse);
      ink.undo();
      expect(ink.strokes, [a, b, c]);
      ink.dispose();
    });

    test('drawing a new stroke clears the selection', () {
      final ink = InkBuffer();
      draw(ink, 0);
      lasso(ink, const Rect.fromLTRB(-5, -5, 105, 10));
      draw(ink, 50);
      expect(ink.hasSelection, isFalse);
      ink.dispose();
    });
  });

  group('InkBuffer objects', () {
    StickyNote note() => StickyNote(
      box: const Box(x: 200, y: 0, width: 100, height: 100),
      text: 'hi',
    );

    test('hitObject finds the topmost object', () {
      final ink = InkBuffer();
      final s = draw(ink, 50);
      final n = note();
      ink.insert(n);
      expect(ink.hitObject(const Offset(250, 50), 0), same(n));
      expect(ink.hitObject(const Offset(50, 51), 2), same(s));
      expect(ink.hitObject(const Offset(150, 300), 2), isNull);
    });

    test('a draft added by editing is one undo step', () {
      final ink = InkBuffer();
      final n = note();
      ink.beginEdit(n);
      expect(ink.page.objects, isEmpty);
      ink.endEdit(n);
      expect(ink.page.objects, [n]);
      ink.undo();
      expect(ink.page.objects, isEmpty);
    });

    test('editing replaces, removes, or leaves no step when unchanged', () {
      final ink = InkBuffer();
      final n = note();
      ink.insert(n);
      ink
        ..beginEdit(n)
        ..endEdit(n);
      ink.undo();
      expect(ink.page.objects, isEmpty, reason: 'only the insert to undo');
      ink.redo();

      final edited = n.copyWith(text: 'bye');
      ink
        ..beginEdit(n)
        ..endEdit(edited);
      expect(ink.page.objects, [edited]);
      ink
        ..beginEdit(edited)
        ..endEdit(null);
      expect(ink.page.objects, isEmpty);
    });

    test('a note picks up the ink above and wholly on it', () {
      final ink = InkBuffer();
      final under = draw(ink, 40);
      final n = StickyNote(
        box: const Box(x: -10, y: 0, width: 120, height: 100),
        text: '',
      );
      ink.insert(n);
      final on = draw(ink, 50);
      draw(ink, 200);
      expect(ink.withInkOn(n), [n, on]);
      expect(ink.withInkOn(under), [under]);
    });

    test('replaceSelection swaps in place and selects the copies', () {
      final ink = InkBuffer();
      final below = draw(ink, 0);
      final n = note();
      ink.insert(n);
      final moved = n.withBox(n.box.translate(10, 0));
      ink.replaceSelection([moved]);
      expect(ink.page.objects, [below, moved]);
      expect(ink.selected, [moved]);
      ink.undo();
      expect(ink.page.objects, [below, n]);
    });
  });

  test('replaceWith swaps strokes for one object in one undo step', () {
    final ink = InkBuffer();
    final a = draw(ink, 0);
    final b = draw(ink, 20);
    final text = TextBlock(
      box: const Box(x: 0, y: 0, width: 100, height: 20),
      text: 'hi',
    );
    ink
      ..select([a, b])
      ..replaceWith([a, b], text);
    expect(ink.page.objects, [text]);
    expect(ink.selected, [text]);
    ink.undo();
    expect(ink.page.objects, [a, b]);
  });

  test('switching to dark paper is not an edit', () {
    final ink = InkBuffer();
    draw(ink, 0);
    final revision = ink.revision.value;
    ink.dark = true;
    expect(ink.dark, isTrue);
    expect(ink.revision.value, revision);
    expect(ink.history.value, (undo: true, redo: false));
  });

  test('holding still snaps the live stroke; jitter after it is ignored', () {
    final ink = InkBuffer();
    final s = Stroke(
      brush: StrokeBrush.pen,
      color: 0xFF000000,
      minWidth: 1,
      maxWidth: 2,
      unit: 1,
    );
    ink.begin(s, Offset.zero, 0.5, Duration.zero);
    for (var i = 1; i <= 20; i++) {
      ink.extend(
        Offset(i * 10.0, i.isEven ? 1 : -1),
        0.5,
        Duration(milliseconds: i * 8),
      );
    }
    ink
      ..snapLive()
      ..extend(const Offset(205, 3), 0.5, const Duration(milliseconds: 900))
      ..commit();
    final line = ink.page.objects.single as Stroke;
    expect(line, isNot(same(s)));
    expect(line.x(line.length - 1), 200);
    for (var i = 0; i < line.length; i++) {
      expect(line.y(i), closeTo(line.x(i) / 200, 1e-4));
    }
    ink.undo();
    expect(ink.page.objects, isEmpty);
  });
}
