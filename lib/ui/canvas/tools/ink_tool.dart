import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';

/// Tools on the palette.
enum InkTool {
  pen,
  pencil,
  eraser,

  /// Draw a loop to select strokes, then drag to move or delete them.
  lasso;

  /// Whether the tool has a thickness slider.
  bool get hasThickness => this != lasso;
}

/// What holding the pen's barrel button does while the tip is down.
enum PenButtonAction { erase, pan, lasso }

/// Allowed thickness per tool, in logical pixels.
const Map<InkTool, ({double min, double max})> kThicknessRange = {
  InkTool.pen: (min: 1, max: 24),
  InkTool.pencil: (min: 1, max: 24),
  InkTool.eraser: (min: 6, max: 80),
  InkTool.lasso: (min: 1, max: 1),
};

const List<Color> kInkColors = [
  Color(0xFF1C1C1E),
  Color(0xFF0A84FF),
  Color(0xFFFF3B30),
  Color(0xFF34C759),
  Color(0xFFFF9F0A),
  Color(0xFFAF52DE),
];

/// What the eraser removes.
enum EraserMode {
  /// Whole strokes it touches.
  stroke,

  /// Only the ink under it, splitting strokes.
  partial,
}

/// How pen pressure maps to width: `pressure ^ exponent`.
enum PressureCurve {
  /// Reaches full width with a light touch.
  light(0.6),
  normal(1),

  /// Needs a firm press for full width.
  firm(1.7);

  const PressureCurve(this.exponent);

  final double exponent;

  /// Maps raw normalised pressure (0..1) through the curve.
  double apply(double pressure) =>
      math.pow(pressure.clamp(0.0, 1.0), exponent).toDouble();
}

/// Current tool, colour, per-tool thickness, eraser mode and pressure
/// curve. Immutable.
@immutable
class ToolSettings {
  const ToolSettings({
    this.tool = InkTool.pen,
    this.color = const Color(0xFF1C1C1E),
    this.thickness = const {
      InkTool.pen: 4,
      InkTool.pencil: 5,
      InkTool.eraser: 24,
    },
    this.eraserMode = EraserMode.stroke,
    this.pressureCurve = PressureCurve.normal,
    this.penButton = PenButtonAction.erase,
  });

  final InkTool tool;
  final Color color;
  final Map<InkTool, double> thickness;
  final EraserMode eraserMode;
  final PressureCurve pressureCurve;
  final PenButtonAction penButton;

  double thicknessOf(InkTool t) => thickness[t] ?? kThicknessRange[t]!.min;

  double get currentThickness => thicknessOf(tool);

  ToolSettings _copy({
    InkTool? tool,
    Color? color,
    Map<InkTool, double>? thickness,
    EraserMode? eraserMode,
    PressureCurve? pressureCurve,
    PenButtonAction? penButton,
  }) => ToolSettings(
    tool: tool ?? this.tool,
    color: color ?? this.color,
    thickness: thickness ?? this.thickness,
    eraserMode: eraserMode ?? this.eraserMode,
    pressureCurve: pressureCurve ?? this.pressureCurve,
    penButton: penButton ?? this.penButton,
  );

  ToolSettings withTool(InkTool t) => _copy(tool: t);

  ToolSettings withColor(Color c) => _copy(color: c);

  ToolSettings withEraserMode(EraserMode m) => _copy(eraserMode: m);

  ToolSettings withPressureCurve(PressureCurve c) => _copy(pressureCurve: c);

  ToolSettings withPenButton(PenButtonAction a) => _copy(penButton: a);

  ToolSettings withThickness(double value) {
    final range = kThicknessRange[tool]!;
    return _copy(
      thickness: {...thickness, tool: value.clamp(range.min, range.max)},
    );
  }
}

/// Pressure-to-width model per tool.
abstract final class InkWidths {
  static ({double min, double max}) forTool(InkTool tool, double thickness) =>
      switch (tool) {
        InkTool.pen => (min: thickness * 0.3, max: thickness),
        InkTool.pencil => (min: thickness * 0.45, max: thickness * 0.8),
        InkTool.eraser || InkTool.lasso => (min: thickness, max: thickness),
      };

  static double at(double min, double max, double pressure) =>
      Stroke.widthBetween(min, max, pressure);
}

/// Pencil shade: light pressure lays down less graphite.
/// Opaque blend with the paper colour, so overlapping segments never bead.
Color pencilShade(Color ink, Color paper, double pressure) =>
    Color.lerp(paper, ink, 0.35 + 0.6 * pressure.clamp(0.0, 1.0))!;
