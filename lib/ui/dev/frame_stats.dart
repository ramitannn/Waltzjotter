import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter/scheduler.dart' show SchedulerBinding;

/// Collects frame timings during a profiling run and writes a summary to
/// `%TEMP%\waltzjotter_frames.txt`. Profile or release builds only; debug
/// timings are meaningless.
class FrameStats {
  final List<FrameTiming> _frames = [];
  bool _running = false;

  void start() {
    if (_running) return;
    _running = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) => _frames.addAll(timings);

  /// Stops collecting and writes the summary, labelled with [label].
  void stopAndWrite(String label) {
    if (!_running) return;
    _running = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    final file = File('${Directory.systemTemp.path}/waltzjotter_frames.txt');
    file.writeAsStringSync(_summary(label));
  }

  String _summary(String label) {
    String row(String name, Iterable<Duration> values) {
      final ms = values.map((d) => d.inMicroseconds / 1000).toList()..sort();
      if (ms.isEmpty) return '$name: no frames';
      double pct(double p) => ms[((ms.length - 1) * p).round()];
      String f(double v) => v.toStringAsFixed(1).padLeft(6);
      return '${name.padRight(8)} p50 ${f(pct(0.5))}  p90 ${f(pct(0.9))}  '
          'p99 ${f(pct(0.99))}  max ${f(ms.last)} ms';
    }

    final over = _frames
        .where((t) => t.totalSpan > const Duration(microseconds: 16667))
        .length;
    return [
      label,
      'frames   ${_frames.length}, over 16.7 ms: $over',
      row('build', _frames.map((t) => t.buildDuration)),
      row('raster', _frames.map((t) => t.rasterDuration)),
      row('total', _frames.map((t) => t.totalSpan)),
      '',
    ].join('\n');
  }
}
