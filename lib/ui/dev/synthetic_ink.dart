import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// Stroke count for profiling, set with
/// `--dart-define=WJ_SYNTHETIC_STROKES=500`. Zero in normal builds.
const int kSyntheticStrokes = int.fromEnvironment('WJ_SYNTHETIC_STROKES');

/// Set `--dart-define=WJ_AUTO_CAMERA=true` to pan and zoom continuously,
/// for memory and frame-time profiling without hands on the device.
const bool kAutoCamera = bool.fromEnvironment('WJ_AUTO_CAMERA');

/// Handwriting-like wavy strokes, deterministic. The area grows with
/// [count] so density stays near 500 strokes per 1400x800.
List<Stroke> syntheticStrokes(int count) {
  final grow = math.sqrt(math.max(count, 500) / 500);
  final area = Size(1400 * grow, 800 * grow);
  final rng = math.Random(42);
  return [
    for (var n = 0; n < count; n++)
      _stroke(
        rng,
        Offset(rng.nextDouble() * area.width, rng.nextDouble() * area.height),
      ),
  ];
}

Stroke _stroke(math.Random rng, Offset start) {
  final s = Stroke(
    brush: StrokeBrush.pen,
    color: kInkColors[rng.nextInt(kInkColors.length)].toARGB32(),
    minWidth: 1.2,
    maxWidth: 4,
    unit: 1,
  );
  final length = 40 + rng.nextInt(80);
  final phase = rng.nextDouble() * math.pi * 2;
  for (var i = 0; i < length; i++) {
    final t = i.toDouble();
    s.add(
      start.dx + t * 1.5,
      start.dy + math.sin(t * 0.35 + phase) * 9,
      0.4 + 0.5 * math.sin(t * 0.1).abs(),
      Duration(milliseconds: i * 7),
    );
  }
  return s..seal();
}
