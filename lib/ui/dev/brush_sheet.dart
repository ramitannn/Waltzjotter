import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// Set `--dart-define=WJ_BRUSH_SHEET=true` to render every brush to
/// `%TEMP%\waltzjotter_brushes.png` and exit, for checking brush looks
/// without the device.
const bool kBrushSheet = bool.fromEnvironment('WJ_BRUSH_SHEET');

/// Renders the sheet at [scale] device pixels per page unit and writes it.
Future<String> writeBrushSheet({double scale = 2}) async {
  const size = Size(900, 640);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.canvas);
  final map = (scale: scale, dx: 0.0, dy: 0.0);

  // Each drawing tool: a slow pressure swell, then a fast light scribble.
  var y = 50.0;
  for (final tool in InkTool.values.where((t) => t.draws)) {
    final w = InkWidths.forTool(tool, tool == InkTool.highlighter ? 22 : 10);
    final color = tool == InkTool.highlighter
        ? kHighlighterYellow
        : kInkColors[InkTool.values.indexOf(tool) % kInkColors.length];
    Stroke stroke(double x0, double length, double msPerSample, bool swell) {
      final s = Stroke(
        brush: tool.brush!,
        color: color.toARGB32(),
        minWidth: w.min,
        maxWidth: w.max,
        unit: 1,
      );
      for (var i = 0; i <= length / 3; i++) {
        final t = i * 3 / length;
        s.add(
          x0 + t * length,
          y + math.sin(t * math.pi * 3) * 14,
          swell ? math.sin(t * math.pi) : 0.35,
          Duration(microseconds: (i * msPerSample * 1000).round()),
        );
      }
      return s..seal();
    }

    paintStroke(canvas, stroke(40, 380, 8, true), map);
    paintStroke(canvas, stroke(470, 380, 0.6, false), map);
    y += 80;
  }

  // Highlighter and marker over dark pen writing: multiply must keep the
  // ink dark, and overlapping marker strokes should build up.
  Stroke line(
    InkTool tool,
    Color c,
    double x0,
    double y0,
    double x1,
    double y1,
    double width,
  ) {
    final s = Stroke(
      brush: tool.brush!,
      color: c.toARGB32(),
      minWidth: width,
      maxWidth: width,
      unit: 1,
    );
    for (var i = 0; i <= 60; i++) {
      final t = i / 60;
      s.add(
        x0 + (x1 - x0) * t,
        y0 + (y1 - y0) * t,
        0.7,
        Duration(milliseconds: i * 8),
      );
    }
    return s..seal();
  }

  paintStroke(
    canvas,
    line(InkTool.pen, AppColors.ink, 60, 500, 400, 500, 4),
    map,
  );
  paintStroke(
    canvas,
    line(InkTool.pen, AppColors.ink, 60, 530, 400, 530, 4),
    map,
  );
  paintStroke(
    canvas,
    line(InkTool.highlighter, kHighlighterYellow, 40, 515, 420, 515, 34),
    map,
  );
  paintStroke(
    canvas,
    line(InkTool.marker, kInkColors[1], 480, 480, 860, 560, 14),
    map,
  );
  paintStroke(
    canvas,
    line(InkTool.marker, kInkColors[2], 480, 560, 860, 480, 14),
    map,
  );

  final picture = recorder.endRecording();
  final image = picture.toImageSync(
    (size.width * scale).round(),
    (size.height * scale).round(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  final file = File('${Directory.systemTemp.path}/waltzjotter_brushes.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}
