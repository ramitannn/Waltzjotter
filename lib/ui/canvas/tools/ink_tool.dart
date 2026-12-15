import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

/// Tools on the palette, top to bottom.
enum InkTool {
  pen,
  marker,
  highlighter,
  pencil,
  crayon,
  eraser,

  /// Draw a loop to select strokes, then drag to move or delete them.
  lasso;

  /// The brush this tool draws with, or null if it does not draw.
  StrokeBrush? get brush => switch (this) {
    pen => StrokeBrush.pen,
    marker => StrokeBrush.marker,
    highlighter => StrokeBrush.highlighter,
    pencil => StrokeBrush.pencil,
    crayon => StrokeBrush.crayon,
    eraser || lasso => null,
  };

  bool get draws => brush != null;

  /// Whether the tool has a thickness slider.
  bool get hasThickness => this != lasso;

  /// Key that picks this tool on the canvas.
  String get shortcut => switch (this) {
    pen => 'p',
    marker => 'm',
    highlighter => 'h',
    pencil => 'n',
    crayon => 'c',
    eraser => 'e',
    lasso => 'v',
  };
}

/// What holding the pen's barrel button does while the tip is down.
enum PenButtonAction { erase, pan, lasso }

/// Allowed thickness per tool, in logical pixels.
const Map<InkTool, ({double min, double max})> kThicknessRange = {
  InkTool.pen: (min: 1, max: 24),
  InkTool.marker: (min: 2, max: 30),
  InkTool.highlighter: (min: 8, max: 48),
  InkTool.pencil: (min: 1, max: 24),
  InkTool.crayon: (min: 3, max: 36),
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

const Color kHighlighterYellow = Color(0xFFFFD60A);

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

/// Current tool, per-tool colour and thickness, eraser mode, pressure
/// curve and barrel button. Immutable.
@immutable
class ToolSettings {
  const ToolSettings({
    this.tool = InkTool.pen,
    this.colors = const {InkTool.highlighter: kHighlighterYellow},
    this.thickness = const {
      InkTool.pen: 4,
      InkTool.marker: 8,
      InkTool.highlighter: 20,
      InkTool.pencil: 5,
      InkTool.crayon: 10,
      InkTool.eraser: 24,
    },
    this.eraserMode = EraserMode.stroke,
    this.pressureCurve = PressureCurve.normal,
    this.penButton = PenButtonAction.erase,
    this.prediction = true,
  });

  /// Colour for drawing tools without an entry in [colors].
  static const Color defaultColor = Color(0xFF1C1C1E);

  final InkTool tool;

  /// Each drawing tool keeps its own colour, as on a real pen tray.
  final Map<InkTool, Color> colors;
  final Map<InkTool, double> thickness;
  final EraserMode eraserMode;
  final PressureCurve pressureCurve;
  final PenButtonAction penButton;

  /// Draws a short predicted tip ahead of the pen to hide input lag.
  final bool prediction;

  double thicknessOf(InkTool t) => thickness[t] ?? kThicknessRange[t]!.min;

  double get currentThickness => thicknessOf(tool);

  Color colorOf(InkTool t) => colors[t] ?? defaultColor;

  /// The current tool's colour.
  Color get color => colorOf(tool);

  ToolSettings _copy({
    InkTool? tool,
    Map<InkTool, Color>? colors,
    Map<InkTool, double>? thickness,
    EraserMode? eraserMode,
    PressureCurve? pressureCurve,
    PenButtonAction? penButton,
    bool? prediction,
  }) => ToolSettings(
    tool: tool ?? this.tool,
    colors: colors ?? this.colors,
    thickness: thickness ?? this.thickness,
    eraserMode: eraserMode ?? this.eraserMode,
    pressureCurve: pressureCurve ?? this.pressureCurve,
    penButton: penButton ?? this.penButton,
    prediction: prediction ?? this.prediction,
  );

  ToolSettings withTool(InkTool t) => _copy(tool: t);

  /// Sets the current tool's colour; ignored for tools that do not draw.
  ToolSettings withColor(Color c) =>
      tool.draws ? _copy(colors: {...colors, tool: c}) : this;

  ToolSettings withEraserMode(EraserMode m) => _copy(eraserMode: m);

  ToolSettings withPressureCurve(PressureCurve c) => _copy(pressureCurve: c);

  ToolSettings withPenButton(PenButtonAction a) => _copy(penButton: a);

  ToolSettings withPrediction(bool on) => _copy(prediction: on);

  ToolSettings withThickness(double value) {
    final range = kThicknessRange[tool]!;
    return _copy(
      thickness: {...thickness, tool: value.clamp(range.min, range.max)},
    );
  }
}

/// Pressure-to-width model per tool: the stroke's width at zero and full
/// pressure, from the slider thickness.
abstract final class InkWidths {
  static ({double min, double max}) forTool(InkTool tool, double thickness) =>
      switch (tool) {
        InkTool.pen => (min: thickness * 0.3, max: thickness),
        // Felt tip: barely responds to pressure.
        InkTool.marker => (min: thickness * 0.8, max: thickness),
        // Chisel tip ignores pressure; speed thins it towards min.
        InkTool.highlighter => (min: thickness * 0.55, max: thickness),
        InkTool.pencil => (min: thickness * 0.45, max: thickness * 0.8),
        InkTool.crayon => (min: thickness * 0.6, max: thickness),
        InkTool.eraser || InkTool.lasso => (min: thickness, max: thickness),
      };

  static double at(double min, double max, double pressure) =>
      Stroke.widthBetween(min, max, pressure);
}

/// Pencil shade: light pressure lays down less graphite.
/// Opaque blend with the paper colour, so overlapping segments never bead.
/// Used when the grain shader is unavailable.
Color pencilShade(Color ink, Color paper, double pressure) =>
    Color.lerp(paper, ink, 0.35 + 0.6 * pressure.clamp(0.0, 1.0))!;
