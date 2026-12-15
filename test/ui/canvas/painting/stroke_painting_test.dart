import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';

/// Alpha at each x along y = 10 after painting [s] into a 100x20 image.
Future<List<int>> _alphaRow(Stroke s) async {
  final recorder = ui.PictureRecorder();
  paintStroke(Canvas(recorder), s, (scale: 1, dx: 0, dy: 0));
  final image = await recorder.endRecording().toImage(100, 20);
  final bytes = (await image.toByteData())!;
  return [for (var x = 0; x < 100; x++) bytes.getUint8((10 * 100 + x) * 4 + 3)];
}

void main() {
  test('inkColor shows near-black ink near-white on dark paper only', () {
    const black = 0xFF1C1C1E;
    const blue = 0xFF0A84FF;
    expect(inkColor(black), const Color(black));
    expect(inkColor(black, dark: true), const Color(0xFFF2F2F7));
    expect(inkColor(blue, dark: true), const Color(blue));
    // Keeps the ink's own transparency.
    expect(inkColor(0x80000000, dark: true).a, closeTo(0x80 / 255, 1e-3));
  });

  testWidgets('a moved stroke paints where it moved to', (tester) async {
    await tester.runAsync(() async {
      final s = Stroke.sealed(
        brush: StrokeBrush.pen,
        color: 0xFF000000,
        minWidth: 4,
        maxWidth: 4,
        unit: 1,
        samples: Float32List.fromList([5, 10, 1, 0, 35, 10, 1, 50]),
      );
      final before = await _alphaRow(s);
      expect(before[20], greaterThan(0));
      expect(before[75], 0);

      s.translate(50, 0);
      final after = await _alphaRow(s);
      expect(after[20], 0);
      expect(after[75], greaterThan(0));
    });
  });
}
