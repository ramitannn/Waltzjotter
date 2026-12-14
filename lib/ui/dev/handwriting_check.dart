import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:waltzjotter/data/services/handwriting.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

/// Set `--dart-define=WJ_HANDWRITING_CHECK=true` to run synthetic strokes
/// through the native recogniser, write the outcome to
/// `%TEMP%\waltzjotter_handwriting.txt` and exit. Proves the InkAnalyzer
/// pipeline works in this desktop app without the pen.
const bool kHandwritingCheck = bool.fromEnvironment('WJ_HANDWRITING_CHECK');

Future<String> runHandwritingCheck() async {
  Stroke stroke(List<(double, double)> points) => Stroke.sealed(
    brush: StrokeBrush.pen,
    color: 0xFF000000,
    minWidth: 2,
    maxWidth: 3,
    unit: 1,
    samples: Float32List.fromList([
      for (final (i, (x, y)) in points.indexed) ...[x, y, 0.5, i * 8.0],
    ]),
  );
  // "lo": a tall line, then a loop to its right.
  final strokes = [
    stroke([for (var y = 0.0; y <= 60; y += 4) (10, y)]),
    stroke([
      for (var a = 0.0; a <= 2 * math.pi + 0.3; a += 0.2)
        (50 + 14 * math.sin(a), 46 - 14 * math.cos(a)),
    ]),
  ];
  String outcome;
  try {
    outcome = 'ok: "${await Handwriting.recognize(strokes)}"';
  } on PlatformException catch (e) {
    outcome = 'error: ${e.code} ${e.message}';
  } on MissingPluginException {
    outcome = 'error: channel not registered';
  }
  final path =
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'waltzjotter_handwriting.txt';
  File(path).writeAsStringSync('$outcome\n');
  return outcome;
}
