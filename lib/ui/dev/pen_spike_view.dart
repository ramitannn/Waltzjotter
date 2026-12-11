import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show kDebugMode, kProfileMode;
import 'package:flutter/gestures.dart'
    show PointerCancelEvent, PointerHoverEvent, PointerUpEvent;
import 'package:material_ui/material_ui.dart';

/// Step 0 spike: verifies what the Flutter Windows embedder reports for the
/// pen on the target device, and gives a feel for ink latency.
/// Throwaway code. Delete once the pen engine exists.
///
/// Latency measures already applied here (the real engine keeps them):
/// - finished strokes are baked into one cached `ui.Picture`
/// - only the live stroke repaints on pointer move
/// - the stats panel is throttled so text layout never runs per event
/// - optional prediction extends the live stroke ahead of the last point
class PenSpikeView extends StatefulWidget {
  const PenSpikeView({super.key});

  @override
  State<PenSpikeView> createState() => _PenSpikeViewState();
}

class _PenSpikeViewState extends State<PenSpikeView> {
  final _ink = _SpikeInk();
  final _stats = ValueNotifier<_PenStats>(const _PenStats());
  final _predict = ValueNotifier<bool>(true);

  static const _statsInterval = Duration(milliseconds: 100);
  Duration _lastStatsUpdate = Duration.zero;

  // Pressure resolution estimate: smallest non-zero step between samples.
  final Set<double> _pressureValues = {};
  double _smallestStep = double.infinity;
  double _lastPressure = -1;

  // Session summary: survives the mouse-emulation event Windows sends after
  // the pen lifts, which would otherwise overwrite the live readings.
  final Set<String> _kindsDown = {};
  final Set<String> _kindsHover = {};
  double _maxTilt = 0;
  int _buttonsSeen = 0;
  int _peakDownRate = 0;
  final List<Duration> _downStamps = [];

  @override
  void dispose() {
    _ink.dispose();
    _stats.dispose();
    _predict.dispose();
    super.dispose();
  }

  void _onPointer(PointerEvent e) {
    final range = e.pressureMax - e.pressureMin;
    final normalised = range > 0 ? (e.pressure - e.pressureMin) / range : 0.5;

    if (e is PointerDownEvent) {
      _ink.begin(e.localPosition, normalised, e.kind, e.timeStamp);
    } else if (e is PointerMoveEvent && e.down) {
      _ink.extend(e.localPosition, normalised, e.timeStamp);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _ink.commit();
    }

    _collect(e, range);
  }

  void _collect(PointerEvent e, double range) {
    if (e.down) {
      _pressureValues.add(e.pressure);
      if (_lastPressure >= 0) {
        final step = (e.pressure - _lastPressure).abs();
        if (step > 0 && step < _smallestStep) _smallestStep = step;
      }
      _lastPressure = e.pressure;
      _kindsDown.add(e.kind.name);
      if (e.tilt > _maxTilt) _maxTilt = e.tilt;
      _downStamps.add(e.timeStamp);
      while (e.timeStamp - _downStamps.first > const Duration(seconds: 1)) {
        _downStamps.removeAt(0);
      }
      if (_downStamps.length > _peakDownRate) {
        _peakDownRate = _downStamps.length;
      }
    } else {
      _lastPressure = -1;
      if (e is PointerHoverEvent) _kindsHover.add(e.kind.name);
    }
    _buttonsSeen |= e.buttons;

    // Throttle: rebuilding the panel per event costs text layout on the
    // UI thread, which competes with ink.
    if (e.timeStamp - _lastStatsUpdate < _statsInterval &&
        e is! PointerUpEvent) {
      return;
    }
    _lastStatsUpdate = e.timeStamp;

    _stats.value = _PenStats(
      kind: e.kind.name,
      pressure: e.pressure,
      distinctPressures: _pressureValues.length,
      estimatedLevels: _smallestStep.isFinite
          ? (range / _smallestStep).round()
          : 0,
      kindsDown: _kindsDown.join(', '),
      kindsHover: _kindsHover.join(', '),
      maxTiltDeg: _maxTilt * 180 / math.pi,
      buttonsSeen: _buttonsSeen,
      peakDownRate: _peakDownRate,
    );
  }

  void _clear() {
    _ink.clear();
    _pressureValues.clear();
    _smallestStep = double.infinity;
    _kindsDown.clear();
    _kindsHover.clear();
    _maxTilt = 0;
    _buttonsSeen = 0;
    _peakDownRate = 0;
    _downStamps.clear();
    _stats.value = const _PenStats();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointer,
              onPointerMove: _onPointer,
              onPointerUp: _onPointer,
              onPointerCancel: _onPointer,
              onPointerHover: _onPointer,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(painter: _CommittedPainter(_ink)),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _LivePainter(_ink.live, _predict),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 16,
            child: RepaintBoundary(
              child: ValueListenableBuilder<_PenStats>(
                valueListenable: _stats,
                builder: (context, s, _) => _StatsPanel(stats: s),
              ),
            ),
          ),
          Positioned(
            right: 16,
            top: 16,
            child: Row(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: _predict,
                  builder: (context, on, _) => FilterChip(
                    label: Text('Prediction ${on ? 'on' : 'off'}'),
                    selected: on,
                    onSelected: (v) => _predict.value = v,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _clear, child: const Text('Clear')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PenStats {
  const _PenStats({
    this.kind = '-',
    this.pressure = 0,
    this.distinctPressures = 0,
    this.estimatedLevels = 0,
    this.kindsDown = '',
    this.kindsHover = '',
    this.maxTiltDeg = 0,
    this.buttonsSeen = 0,
    this.peakDownRate = 0,
  });

  final String kind;
  final double pressure;
  final int distinctPressures;
  final int estimatedLevels;
  final String kindsDown;
  final String kindsHover;
  final double maxTiltDeg;
  final int buttonsSeen;
  final int peakDownRate;
}

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({required this.stats});

  final _PenStats stats;

  static String get _buildMode => kDebugMode
      ? 'DEBUG (slow, not representative)'
      : kProfileMode
      ? 'profile'
      : 'release';

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final lines = [
      'build mode        $_buildMode',
      'last device kind  ${s.kind}',
      'pressure          ${s.pressure.toStringAsFixed(1)}',
      'distinct values   ${s.distinctPressures}',
      'est. levels       ${s.estimatedLevels}',
      'kinds while down  ${s.kindsDown.isEmpty ? '-' : s.kindsDown}',
      'kinds hovering    ${s.kindsHover.isEmpty ? '-' : s.kindsHover}',
      'max tilt (deg)    ${s.maxTiltDeg.toStringAsFixed(1)}',
      'buttons seen      0x${s.buttonsSeen.toRadixString(16)}',
      'peak events/s     ${s.peakDownRate}  (while down)',
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xEEFFFFFF),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12)],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          lines.join('\n'),
          style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
        ),
      ),
    );
  }
}

class _SpikeStroke {
  _SpikeStroke(this.kind);

  final PointerDeviceKind kind;
  final List<Offset> points = [];
  final List<double> pressures = [];
  final List<Duration> times = [];

  Color get color => switch (kind) {
    PointerDeviceKind.stylus => const Color(0xFF1C1C1E),
    PointerDeviceKind.invertedStylus => const Color(0xFFFF3B30),
    PointerDeviceKind.touch => const Color(0xFF0A84FF),
    _ => const Color(0xFF8E8E93),
  };
}

/// The stroke being drawn. Its own notifier so only the live layer repaints.
class _LiveStroke extends ChangeNotifier {
  _SpikeStroke? stroke;

  void changed() => notifyListeners();
}

/// Ink buffer. Finished strokes are baked into [committed] once, so the cost
/// of a pointer move does not grow with the number of strokes on the page.
class _SpikeInk extends ChangeNotifier {
  final live = _LiveStroke();
  ui.Picture? committed;

  void begin(Offset p, double pressure, PointerDeviceKind kind, Duration t) {
    commit();
    live.stroke = _SpikeStroke(kind)
      ..points.add(p)
      ..pressures.add(pressure)
      ..times.add(t);
    live.changed();
  }

  void extend(Offset p, double pressure, Duration t) {
    final s = live.stroke;
    if (s == null) return;
    s.points.add(p);
    s.pressures.add(pressure);
    s.times.add(t);
    live.changed();
  }

  void commit() {
    final s = live.stroke;
    if (s == null) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final previous = committed;
    if (previous != null) canvas.drawPicture(previous);
    _paintStroke(canvas, s);
    committed = recorder.endRecording();
    previous?.dispose();
    live.stroke = null;
    live.changed();
    notifyListeners();
  }

  void clear() {
    committed?.dispose();
    committed = null;
    live.stroke = null;
    live.changed();
    notifyListeners();
  }

  @override
  void dispose() {
    committed?.dispose();
    live.dispose();
    super.dispose();
  }
}

const double _maxWidth = 6;

double _width(double pressure) => ui.lerpDouble(0.6, _maxWidth, pressure)!;

void _paintStroke(Canvas canvas, _SpikeStroke s) {
  final pts = s.points;
  final paint = Paint()
    ..color = s.color
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  if (pts.length == 1) {
    canvas.drawCircle(pts.first, _width(s.pressures.first) / 2, paint);
    return;
  }
  paint.style = PaintingStyle.stroke;
  for (var i = 1; i < pts.length; i++) {
    paint.strokeWidth = _width(s.pressures[i]);
    canvas.drawLine(pts[i - 1], pts[i], paint);
  }
}

class _CommittedPainter extends CustomPainter {
  _CommittedPainter(this.ink) : super(repaint: ink);

  final _SpikeInk ink;

  @override
  void paint(Canvas canvas, Size size) {
    final picture = ink.committed;
    if (picture != null) canvas.drawPicture(picture);
  }

  @override
  bool shouldRepaint(_CommittedPainter old) => old.ink != ink;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.live, this.predict)
    : super(repaint: Listenable.merge([live, predict]));

  final _LiveStroke live;
  final ValueNotifier<bool> predict;

  /// How far ahead to extrapolate. About one to two frames at 60 Hz.
  static const _lookAhead = Duration(milliseconds: 24);
  static const double _maxPredictPx = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final s = live.stroke;
    if (s == null) return;
    _paintStroke(canvas, s);
    if (predict.value) _paintPrediction(canvas, s);
  }

  /// Linear extrapolation from the velocity over the last few samples.
  /// Drawn only on the live layer, so it is replaced every frame and
  /// discarded when the stroke commits.
  void _paintPrediction(Canvas canvas, _SpikeStroke s) {
    final n = s.points.length;
    if (n < 3) return;
    final a = n - 3;
    final dtUs = (s.times[n - 1] - s.times[a]).inMicroseconds;
    if (dtUs <= 0) return;
    final velocity = (s.points[n - 1] - s.points[a]) / dtUs.toDouble();
    var ahead = velocity * _lookAhead.inMicroseconds.toDouble();
    if (ahead.distance > _maxPredictPx) {
      ahead = ahead / ahead.distance * _maxPredictPx;
    }
    final paint = Paint()
      ..color = s.color
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width(s.pressures[n - 1]);
    canvas.drawLine(s.points[n - 1], s.points[n - 1] + ahead, paint);
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.live != live || old.predict != predict;
}
