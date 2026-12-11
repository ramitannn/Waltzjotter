import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/ink_buffer.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// Draws a short horizontal stroke at height [y] and returns it.
InkStroke draw(InkBuffer ink, double y) {
  final s = InkStroke(
    tool: InkTool.pen,
    color: const Color(0xFF000000),
    minWidth: 1,
    maxWidth: 2,
    unit: 1,
  );
  ink
    ..begin(s, Offset(0, y), 0.5, Duration.zero)
    ..extend(Offset(20, y), 0.5, const Duration(milliseconds: 10))
    ..commit();
  return s;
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
      ink
        ..beginErase()
        ..eraseAt(const Offset(10, 100), 2)
        ..eraseAt(const Offset(10, 0), 2)
        ..endErase();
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
      ink
        ..beginErase()
        ..eraseAt(const Offset(500, 500), 2)
        ..endErase()
        ..undo();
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
}
