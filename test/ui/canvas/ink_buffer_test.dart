import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/ink_buffer.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// Draws a horizontal stroke from x = 0 to 100 at height [y], sampled every
/// 10 units, and returns it.
InkStroke draw(InkBuffer ink, double y) {
  final s = InkStroke(
    tool: InkTool.pen,
    color: const Color(0xFF000000),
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
      expect(left.bounds.right, lessThan(50));
      expect(right.bounds.left, greaterThan(50));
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
      expect(ink.strokes.single.bounds.left, greaterThan(0));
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
      expect(a.point(0), const Offset(20, 40));
      expect(ink.selectionBounds.value!.top, closeTo(39, 1e-6));
      ink.undo();
      expect(a.point(0), Offset.zero);
      expect(ink.hasSelection, isFalse);
      ink.redo();
      expect(a.point(0), const Offset(20, 40));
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

  group('InkStroke storage', () {
    test('packs samples and grows past its initial capacity', () {
      final s = InkStroke(
        tool: InkTool.pen,
        color: const Color(0xFF000000),
        minWidth: 1,
        maxWidth: 2,
        unit: 1,
      );
      for (var i = 0; i < 200; i++) {
        s.add(
          Offset(i.toDouble(), -i.toDouble()),
          i / 200,
          Duration(milliseconds: 1000 + i),
        );
      }
      s.seal();
      expect(s.length, 200);
      expect(s.point(150), const Offset(150, -150));
      expect(s.pressure(100), closeTo(0.5, 1e-6));
      expect(s.timeMs(10), closeTo(10, 1e-6));
      expect(s.bounds, const Rect.fromLTRB(0, -199, 199, 0));
      expect(s.samples.length, 200 * InkStroke.stride);
    });
  });
}
