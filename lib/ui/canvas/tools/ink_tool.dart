import 'package:material_ui/material_ui.dart';

/// Drawing tools on the palette.
enum InkTool { pen, pencil, eraser }

/// Allowed thickness per tool, in logical pixels.
const Map<InkTool, ({double min, double max})> kThicknessRange = {
  InkTool.pen: (min: 1, max: 24),
  InkTool.pencil: (min: 1, max: 24),
  InkTool.eraser: (min: 6, max: 80),
};

const List<Color> kInkColors = [
  Color(0xFF1C1C1E),
  Color(0xFF0A84FF),
  Color(0xFFFF3B30),
  Color(0xFF34C759),
  Color(0xFFFF9F0A),
  Color(0xFFAF52DE),
];

/// Current tool, colour and per-tool thickness. Immutable.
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
  });

  final InkTool tool;
  final Color color;
  final Map<InkTool, double> thickness;

  double thicknessOf(InkTool t) => thickness[t] ?? kThicknessRange[t]!.min;

  double get currentThickness => thicknessOf(tool);

  ToolSettings withTool(InkTool t) =>
      ToolSettings(tool: t, color: color, thickness: thickness);

  ToolSettings withColor(Color c) =>
      ToolSettings(tool: tool, color: c, thickness: thickness);

  ToolSettings withThickness(double value) {
    final range = kThicknessRange[tool]!;
    return ToolSettings(
      tool: tool,
      color: color,
      thickness: {...thickness, tool: value.clamp(range.min, range.max)},
    );
  }
}

/// Width model shared by the Flutter renderer and the native wet-ink trail,
/// so the two draw the same stroke width for the same pressure.
abstract final class InkWidths {
  static ({double min, double max}) forTool(InkTool tool, double thickness) =>
      switch (tool) {
        InkTool.pen => (min: thickness * 0.3, max: thickness),
        InkTool.pencil => (min: thickness * 0.45, max: thickness * 0.8),
        InkTool.eraser => (min: thickness, max: thickness),
      };

  static double at(double min, double max, double pressure) =>
      min + (max - min) * pressure.clamp(0.0, 1.0);
}

/// Pencil shade: light pressure lays down less graphite.
/// Opaque blend with the paper colour, so overlapping segments never bead.
Color pencilShade(Color ink, Color paper, double pressure) =>
    Color.lerp(paper, ink, 0.35 + 0.6 * pressure.clamp(0.0, 1.0))!;
