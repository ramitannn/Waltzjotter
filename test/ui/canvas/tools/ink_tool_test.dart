import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

void main() {
  group('ToolSettings', () {
    test('thickness is remembered per tool', () {
      var s = const ToolSettings().withThickness(10);
      s = s.withTool(InkTool.eraser).withThickness(50);
      expect(s.withTool(InkTool.pen).currentThickness, 10);
      expect(s.currentThickness, 50);
    });

    test('thickness is clamped to the tool range', () {
      final s = const ToolSettings().withThickness(999);
      expect(s.currentThickness, kThicknessRange[InkTool.pen]!.max);
      final e = s.withTool(InkTool.eraser).withThickness(0);
      expect(e.currentThickness, kThicknessRange[InkTool.eraser]!.min);
    });

    test('switching tool keeps the colour', () {
      final s = const ToolSettings()
          .withColor(kInkColors[2])
          .withTool(InkTool.pencil);
      expect(s.color, kInkColors[2]);
    });
  });

  group('InkWidths', () {
    test('pen spans 30 to 100 percent of thickness', () {
      final w = InkWidths.forTool(InkTool.pen, 10);
      expect(InkWidths.at(w.min, w.max, 0), closeTo(3, 1e-9));
      expect(InkWidths.at(w.min, w.max, 1), closeTo(10, 1e-9));
    });

    test('pressure outside 0..1 is clamped', () {
      expect(InkWidths.at(2, 8, -1), 2);
      expect(InkWidths.at(2, 8, 5), 8);
    });
  });

  test('pencil shade darkens with pressure', () {
    const ink = Color(0xFF000000);
    const paper = Color(0xFFFFFFFF);
    final light = pencilShade(ink, paper, 0).r;
    final dark = pencilShade(ink, paper, 1).r;
    expect(dark, lessThan(light));
  });
}
