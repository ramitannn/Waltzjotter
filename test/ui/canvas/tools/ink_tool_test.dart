import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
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

    test('each drawing tool keeps its own colour', () {
      final s = const ToolSettings()
          .withColor(kInkColors[2])
          .withTool(InkTool.pencil)
          .withColor(kInkColors[1]);
      expect(s.colorOf(InkTool.pen), kInkColors[2]);
      expect(s.color, kInkColors[1]);
      expect(s.colorOf(InkTool.marker), ToolSettings.defaultColor);
    });

    test('highlighter starts yellow', () {
      expect(
        const ToolSettings().colorOf(InkTool.highlighter),
        kHighlighterYellow,
      );
    });

    test('colour changes are ignored for tools that do not draw', () {
      final s = const ToolSettings().withTool(InkTool.eraser);
      expect(s.withColor(kInkColors[3]).colors, s.colors);
    });

    test('drawing tools map to a brush; eraser and lasso do not', () {
      for (final t in InkTool.values) {
        expect(t.draws, t != InkTool.eraser && t != InkTool.lasso);
      }
      expect(InkTool.crayon.brush, StrokeBrush.crayon);
    });

    test('every tool has a thickness range and a width model', () {
      for (final t in InkTool.values) {
        final range = kThicknessRange[t]!;
        final w = InkWidths.forTool(t, range.max);
        expect(w.min, lessThanOrEqualTo(w.max));
      }
    });
  });

  group('PressureCurve', () {
    test('normal is linear', () {
      expect(PressureCurve.normal.apply(0.3), closeTo(0.3, 1e-9));
    });

    test('light reaches width sooner, firm later; ends fixed', () {
      expect(PressureCurve.light.apply(0.3), greaterThan(0.3));
      expect(PressureCurve.firm.apply(0.3), lessThan(0.3));
      for (final c in PressureCurve.values) {
        expect(c.apply(0), 0);
        expect(c.apply(1), 1);
      }
    });

    test('settings keep the curve and eraser mode across tool changes', () {
      final s = const ToolSettings()
          .withPressureCurve(PressureCurve.firm)
          .withEraserMode(EraserMode.partial)
          .withTool(InkTool.pencil);
      expect(s.pressureCurve, PressureCurve.firm);
      expect(s.eraserMode, EraserMode.partial);
    });

    test('pen button defaults to erase and is kept across changes', () {
      expect(const ToolSettings().penButton, PenButtonAction.erase);
      final s = const ToolSettings()
          .withPenButton(PenButtonAction.lasso)
          .withTool(InkTool.pencil)
          .withColor(kInkColors[1]);
      expect(s.penButton, PenButtonAction.lasso);
    });

    test('prediction defaults on and is kept across changes', () {
      expect(const ToolSettings().prediction, isTrue);
      final s = const ToolSettings()
          .withPrediction(false)
          .withTool(InkTool.marker)
          .withPenButton(PenButtonAction.pan);
      expect(s.prediction, isFalse);
    });

    test('lasso has no thickness', () {
      expect(InkTool.lasso.hasThickness, isFalse);
      expect(InkTool.pen.hasThickness, isTrue);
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
