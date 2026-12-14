import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';

/// Handwriting recognition by Windows' InkAnalyzer, through the native
/// runner (`windows/runner/handwriting.cpp`). Offline; uses whichever
/// handwriting languages Windows has installed.
abstract final class Handwriting {
  static const _channel = MethodChannel('waltzjotter/handwriting');

  /// The text written by [strokes], one line per written line, top to
  /// bottom; empty if nothing was recognised. Throws [PlatformException]
  /// if recognition fails.
  static Future<String> recognize(List<Stroke> strokes) async {
    if (strokes.isEmpty) return '';
    // At the size it was written on screen: page units / unit = pixels.
    final k = 1 / strokes.first.unit;
    final text = await _channel.invokeMethod<String>('recognize', [
      for (final s in strokes) screenPoints(s, k),
    ]);
    return text ?? '';
  }

  /// x, y, pressure, ms per point, scaled by [k] and smoothed the way ink
  /// is drawn (`strokeOutline`'s streamline), so the recogniser sees the
  /// line the user saw, not the pixel-snapped samples. The last point is
  /// kept raw so the stroke still ends at the pen tip.
  static Float64List screenPoints(Stroke s, double k) {
    const pull = 0.55; // 1 - strokeOutline's default streamline
    final out = Float64List(s.length * 4);
    if (s.length == 0) return out;
    var x = s.x(0) * k;
    var y = s.y(0) * k;
    for (var i = 0; i < s.length; i++) {
      final last = i == s.length - 1;
      x = last ? s.x(i) * k : x + (s.x(i) * k - x) * pull;
      y = last ? s.y(i) * k : y + (s.y(i) * k - y) * pull;
      out
        ..[i * 4] = x
        ..[i * 4 + 1] = y
        ..[i * 4 + 2] = s.pressure(i)
        ..[i * 4 + 3] = s.timeMs(i);
    }
    return out;
  }
}
