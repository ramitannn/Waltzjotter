import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show kDebugMode, kProfileMode;
import 'package:flutter/gestures.dart'
    show PointerCancelEvent, PointerHoverEvent, PointerUpEvent;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/stroke_outline.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/palette/tool_palette.dart';

/// Test canvas: pen, pencil and eraser with adjustable thickness,
/// prediction, and optional pen diagnostics.
/// Replaced by the real canvas engine in step 2.
class PenSpikeView extends StatefulWidget {
  const PenSpikeView({super.key});

  @override
  State<PenSpikeView> createState() => _PenSpikeViewState();
}

class _PenSpikeViewState extends State<PenSpikeView> {
  final _ink = _SpikeInk();
  final _stats = ValueNotifier<_PenStats>(const _PenStats());
  final _predict = ValueNotifier<bool>(true);

  ToolSettings _settings = const ToolSettings();

  /// The spike has no undo; the palette's buttons stay disabled.
  final _noHistory = ValueNotifier((undo: false, redo: false));
  bool _showStats = false;

  // Erasing in progress (eraser tool or the pen's eraser end).
  bool _erasing = false;

  static const _statsInterval = Duration(milliseconds: 100);
  Duration _lastStatsUpdate = Duration.zero;
  final Set<double> _pressureValues = {};
  double _smallestStep = double.infinity;
  double _lastPressure = -1;
  final Set<String> _kindsDown = {};
  final Set<String> _kindsHover = {};
  int _buttonsSeen = 0;
  int _peakDownRate = 0;
  final List<Duration> _downStamps = [];

  void _onSettings(ToolSettings s) => setState(() => _settings = s);

  @override
  void dispose() {
    _ink.dispose();
    _stats.dispose();
    _predict.dispose();
    super.dispose();
  }

  InkTool _toolFor(PointerEvent e) => e.kind == PointerDeviceKind.invertedStylus
      ? InkTool.eraser
      : _settings.tool;

  double get _eraserRadius => _settings.thicknessOf(InkTool.eraser) / 2;

  void _onPointer(PointerEvent e) {
    // Palm rejection, simplest form: touch never draws. Touch becomes
    // pan and zoom in step 1.
    if (e.kind == PointerDeviceKind.touch) return;

    final range = e.pressureMax - e.pressureMin;
    final pressure = range > 0 ? (e.pressure - e.pressureMin) / range : 0.5;
    final tool = _toolFor(e);

    if (e is PointerDownEvent) {
      if (tool == InkTool.eraser) {
        _erasing = true;
        _ink.eraseAt(e.localPosition, _eraserRadius);
      } else {
        final w = InkWidths.forTool(tool, _settings.currentThickness);
        _ink.begin(
          _SpikeStroke(tool, _settings.color, w.min, w.max),
          e.localPosition,
          pressure,
          e.timeStamp,
        );
      }
    } else if (e is PointerMoveEvent && e.down) {
      if (_erasing) {
        _ink.eraseAt(e.localPosition, _eraserRadius);
      } else {
        _ink.extend(e.localPosition, pressure, e.timeStamp);
      }
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _erasing = false;
      _ink.commit();
    }

    // Eraser outline follows the pen while hovering or erasing.
    final showCursor =
        tool == InkTool.eraser &&
        (e is PointerHoverEvent || (e.down && _erasing));
    _ink.setCursor(showCursor ? e.localPosition : null, _eraserRadius);

    if (_showStats) _collect(e, range);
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
      _downStamps.add(e.timeStamp);
      while (e.timeStamp - _downStamps.first > const Duration(seconds: 1)) {
        _downStamps.removeAt(0);
      }
      _peakDownRate = math.max(_peakDownRate, _downStamps.length);
    } else {
      _lastPressure = -1;
      if (e is PointerHoverEvent) _kindsHover.add(e.kind.name);
    }
    _buttonsSeen |= e.buttons;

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
      buttonsSeen: _buttonsSeen,
      peakDownRate: _peakDownRate,
    );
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
                    child: CustomPaint(painter: _LivePainter(_ink, _predict)),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 20,
            top: 0,
            bottom: 0,
            child: Center(
              child: ToolPalette(
                settings: _settings,
                onChanged: _onSettings,
                history: _noHistory,
                onUndo: () {},
                onRedo: () {},
                onPickColor: () {},
                onDragUpdate: (_) {},
                onDragEnd: () {},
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
                FilterChip(
                  label: const Text('Stats'),
                  selected: _showStats,
                  onSelected: (v) => setState(() => _showStats = v),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _ink.clear, child: const Text('Clear')),
              ],
            ),
          ),
          if (_showStats)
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
    this.buttonsSeen = 0,
    this.peakDownRate = 0,
  });

  final String kind;
  final double pressure;
  final int distinctPressures;
  final int estimatedLevels;
  final String kindsDown;
  final String kindsHover;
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
  _SpikeStroke(this.tool, this.color, this.minWidth, this.maxWidth);

  final InkTool tool;
  final Color color;
  final double minWidth;
  final double maxWidth;
  final List<Offset> points = [];
  final List<double> pressures = [];
  final List<Duration> times = [];
  Rect bounds = Rect.zero;

  double _pressureSum = 0;

  void add(Offset p, double pressure, Duration t) {
    bounds = points.isEmpty
        ? Rect.fromCircle(center: p, radius: 0)
        : bounds.expandToInclude(Rect.fromCircle(center: p, radius: 0));
    points.add(p);
    pressures.add(pressure);
    times.add(t);
    _pressureSum += pressure;
  }

  double widthAt(int i) => InkWidths.at(minWidth, maxWidth, pressures[i]);

  /// One fill colour per stroke. Pencil shade follows the stroke's average
  /// pressure; per-point shading returns with brush shaders in step 4.
  Color get fillColor => tool == InkTool.pencil
      ? pencilShade(color, AppColors.canvas, _pressureSum / points.length)
      : color;

  /// True if any sample lies within [radius] of [p], allowing for width.
  bool hit(Offset p, double radius) {
    final reach = radius + maxWidth / 2;
    if (!bounds.inflate(reach).contains(p)) return false;
    for (var i = 0; i < points.length; i++) {
      if ((points[i] - p).distance <= radius + widthAt(i) / 2) return true;
    }
    return false;
  }
}

/// Ink buffer: the live stroke repaints alone; finished strokes are baked
/// into one cached picture so pointer cost does not grow with the page.
class _SpikeInk extends ChangeNotifier {
  final live = _LiveLayer();
  final List<_SpikeStroke> strokes = [];
  ui.Picture? committed;

  void begin(_SpikeStroke s, Offset p, double pressure, Duration t) {
    commit();
    s.add(p, pressure, t);
    live.stroke = s;
    live.changed();
  }

  void extend(Offset p, double pressure, Duration t) {
    final s = live.stroke;
    if (s == null) return;
    s.add(p, pressure, t);
    live.changed();
  }

  void commit() {
    final s = live.stroke;
    if (s == null) return;
    strokes.add(s);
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

  /// Stroke eraser: removes whole strokes touched by the eraser circle.
  void eraseAt(Offset p, double radius) {
    final before = strokes.length;
    strokes.removeWhere((s) => s.hit(p, radius));
    if (strokes.length != before) _rebuild();
  }

  void setCursor(Offset? p, double radius) {
    if (live.cursor == p && live.cursorRadius == radius) return;
    live
      ..cursor = p
      ..cursorRadius = radius
      ..changed();
  }

  void clear() {
    strokes.clear();
    live.stroke = null;
    live.changed();
    _rebuild();
  }

  void _rebuild() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in strokes) {
      _paintStroke(canvas, s);
    }
    committed?.dispose();
    committed = recorder.endRecording();
    notifyListeners();
  }

  @override
  void dispose() {
    committed?.dispose();
    live.dispose();
    super.dispose();
  }
}

class _LiveLayer extends ChangeNotifier {
  _SpikeStroke? stroke;
  Offset? cursor;
  double cursorRadius = 0;

  void changed() => notifyListeners();
}

/// Draws a stroke as one smoothed, filled outline (no per-segment joins).
/// [predicted] extends the live stroke towards where the pen is heading.
void _paintStroke(Canvas canvas, _SpikeStroke s, {Offset? predicted}) {
  final samples = <InkSample>[
    for (var i = 0; i < s.points.length; i++)
      (x: s.points[i].dx, y: s.points[i].dy, pressure: s.pressures[i]),
    if (predicted != null)
      (x: predicted.dx, y: predicted.dy, pressure: s.pressures.last),
  ];
  final outline = strokeOutline(
    samples,
    minWidth: s.minWidth,
    maxWidth: s.maxWidth,
  );
  canvas.drawPath(
    _outlinePath(outline),
    Paint()
      ..color = s.fillColor
      ..isAntiAlias = true,
  );
}

/// Closed path through the outline using quadratic curves between
/// midpoints, which rounds off the polygon corners.
Path _outlinePath(Float64List o) {
  final path = Path();
  final n = o.length ~/ 2;
  if (n < 3) return path;
  double x(int i) => o[(i % n) * 2];
  double y(int i) => o[(i % n) * 2 + 1];
  path.moveTo((x(n - 1) + x(0)) / 2, (y(n - 1) + y(0)) / 2);
  for (var i = 0; i < n; i++) {
    path.quadraticBezierTo(
      x(i),
      y(i),
      (x(i) + x(i + 1)) / 2,
      (y(i) + y(i + 1)) / 2,
    );
  }
  return path..close();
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
  _LivePainter(this.ink, this.predict)
    : super(repaint: Listenable.merge([ink.live, predict]));

  final _SpikeInk ink;
  final ValueNotifier<bool> predict;

  static const _lookAhead = Duration(milliseconds: 24);
  static const double _maxPredictPx = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final live = ink.live;
    final s = live.stroke;
    if (s != null) {
      _paintStroke(
        canvas,
        s,
        predicted: predict.value ? _predictedTip(s) : null,
      );
    }
    final c = live.cursor;
    if (c != null) {
      canvas
        ..drawCircle(
          c,
          live.cursorRadius,
          Paint()..color = const Color(0x14000000),
        )
        ..drawCircle(
          c,
          live.cursorRadius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0x66000000),
        );
    }
  }

  /// Linear extrapolation from the velocity over the last few samples.
  Offset? _predictedTip(_SpikeStroke s) {
    final n = s.points.length;
    if (n < 3) return null;
    final a = n - 3;
    final dtUs = (s.times[n - 1] - s.times[a]).inMicroseconds;
    if (dtUs <= 0) return null;
    final velocity = (s.points[n - 1] - s.points[a]) / dtUs.toDouble();
    var ahead = velocity * _lookAhead.inMicroseconds.toDouble();
    if (ahead.distance > _maxPredictPx) {
      ahead = ahead / ahead.distance * _maxPredictPx;
    }
    return s.points[n - 1] + ahead;
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.ink != ink || old.predict != predict;
}
