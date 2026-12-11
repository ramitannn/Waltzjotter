import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/stroke_outline.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// One ink stroke in page coordinates. Replaced by the domain `Stroke`
/// model in step 3.
///
/// Samples are packed in a [Float32List] as (x, y, pressure, time ms since
/// the first sample), 16 bytes each, instead of one object per value.
class InkStroke {
  InkStroke({
    required this.tool,
    required this.color,
    required this.minWidth,
    required this.maxWidth,
    required this.unit,
  });

  /// A sealed piece of [parent] made from packed [samples], for the
  /// partial eraser. Keeps the parent's look, including pencil shade.
  InkStroke.piece(InkStroke parent, Float32List samples)
    : tool = parent.tool,
      color = parent.color,
      minWidth = parent.minWidth,
      maxWidth = parent.maxWidth,
      unit = parent.unit,
      _shadePressure = parent._averagePressure {
    _data = samples;
    _length = samples.length ~/ stride;
    _sealed = true;
    _left = _right = x(0);
    _top = _bottom = y(0);
    for (var i = 0; i < _length; i++) {
      _left = math.min(_left, x(i));
      _right = math.max(_right, x(i));
      _top = math.min(_top, y(i));
      _bottom = math.max(_bottom, y(i));
      _pressureSum += pressure(i);
    }
  }

  /// Floats per sample: x, y, pressure, time ms.
  static const int stride = 4;
  static const int _stride = stride;

  final InkTool tool;
  final Color color;

  /// Widths in page units.
  final double minWidth;
  final double maxWidth;

  /// Page units per screen pixel when the stroke was drawn (1 / zoom).
  /// Scales pixel-based tolerances such as smoothing and prediction.
  final double unit;

  Float32List _data = Float32List(64 * _stride);
  int _length = 0;
  Duration _start = Duration.zero;
  double _pressureSum = 0;

  /// Pencil shade pressure inherited from a parent stroke, if a piece.
  double? _shadePressure;

  double _left = 0;
  double _top = 0;
  double _right = 0;
  double _bottom = 0;

  /// Outline polygon, cached once the stroke is sealed and first painted.
  Float32List? _outline;
  bool _sealed = false;

  int get length => _length;
  double x(int i) => _data[i * _stride];
  double y(int i) => _data[i * _stride + 1];
  double pressure(int i) => _data[i * _stride + 2];

  /// Milliseconds since the first sample.
  double timeMs(int i) => _data[i * _stride + 3];

  Offset point(int i) => Offset(x(i), y(i));

  /// Bounds of the sample centres, not allowing for width.
  Rect get bounds => Rect.fromLTRB(_left, _top, _right, _bottom);

  /// Bounds of the drawn ink, allowing for the widest possible width.
  Rect get inkBounds => bounds.inflate(maxWidth / 2);

  void add(Offset p, double pressure, Duration t) {
    assert(!_sealed, 'stroke is sealed');
    if (_length == 0) {
      _start = t;
      _left = _right = p.dx;
      _top = _bottom = p.dy;
    } else {
      _left = math.min(_left, p.dx);
      _right = math.max(_right, p.dx);
      _top = math.min(_top, p.dy);
      _bottom = math.max(_bottom, p.dy);
    }
    if ((_length + 1) * _stride > _data.length) {
      _data = Float32List(_data.length * 2)..setAll(0, _data);
    }
    final o = _length * _stride;
    _data[o] = p.dx;
    _data[o + 1] = p.dy;
    _data[o + 2] = pressure;
    _data[o + 3] = (t - _start).inMicroseconds / 1000;
    _length++;
    _pressureSum += pressure;
  }

  double widthAt(int i) => InkWidths.at(minWidth, maxWidth, pressure(i));

  /// One fill colour per stroke. Pencil shade follows the stroke's average
  /// pressure; per-point shading returns with brush shaders in step 4.
  Color get fillColor => tool == InkTool.pencil
      ? pencilShade(color, AppColors.canvas, _averagePressure)
      : color;

  double get _averagePressure => _shadePressure ?? _pressureSum / _length;

  /// The packed samples (see [stride]). A view; do not modify.
  Float32List get samples =>
      Float32List.sublistView(_data, 0, _length * _stride);

  /// Marks the stroke finished: trims the sample buffer to size. The
  /// outline is computed on first paint, so off-screen strokes never pay.
  void seal() {
    if (_sealed) return;
    _sealed = true;
    _data = Float32List.fromList(
      Float32List.sublistView(_data, 0, _length * _stride),
    );
  }

  /// Moves the whole stroke by ([dx], [dy]) in page units, keeping any
  /// cached outline in step.
  void translate(double dx, double dy) {
    for (var i = 0; i < _length; i++) {
      _data[i * _stride] += dx;
      _data[i * _stride + 1] += dy;
    }
    _left += dx;
    _right += dx;
    _top += dy;
    _bottom += dy;
    final o = _outline;
    if (o != null) {
      for (var i = 0; i < o.length; i += 2) {
        o[i] += dx;
        o[i + 1] += dy;
      }
    }
  }

  /// True if the stroke passes within [radius] of [p], allowing for width.
  /// Tests segments, not just samples, so fast sparse strokes still hit.
  bool hit(Offset p, double radius) {
    if (!inkBounds.inflate(radius).contains(p)) return false;
    if (_length == 1) {
      return (point(0) - p).distance <= radius + widthAt(0) / 2;
    }
    for (var i = 1; i < _length; i++) {
      final ax = x(i - 1);
      final ay = y(i - 1);
      final abx = x(i) - ax;
      final aby = y(i) - ay;
      final len2 = abx * abx + aby * aby;
      final t = len2 == 0
          ? 0.0
          : (((p.dx - ax) * abx + (p.dy - ay) * aby) / len2).clamp(0.0, 1.0);
      final dx = ax + abx * t - p.dx;
      final dy = ay + aby * t - p.dy;
      final width = widthAt(i - 1) + (widthAt(i) - widthAt(i - 1)) * t;
      final reach = radius + width / 2;
      if (dx * dx + dy * dy <= reach * reach) return true;
    }
    return false;
  }

  /// Linear extrapolation from the velocity over the last few samples,
  /// capped at [maxScreenPx] screen pixels.
  Offset? predictTip(Duration lookAhead, double maxScreenPx) {
    final n = _length;
    if (n < 3) return null;
    final a = n - 3;
    final dtMs = timeMs(n - 1) - timeMs(a);
    if (dtMs <= 0) return null;
    final velocity = (point(n - 1) - point(a)) / dtMs;
    var ahead = velocity * (lookAhead.inMicroseconds / 1000);
    final cap = maxScreenPx * unit;
    if (ahead.distance > cap) ahead = ahead / ahead.distance * cap;
    return point(n - 1) + ahead;
  }

  /// Draws the stroke as one smoothed, filled outline (no per-segment
  /// joins). [predicted] extends it towards where the pen is heading.
  void paint(Canvas canvas, {Offset? predicted}) {
    final Float32List outline;
    if (predicted == null && _sealed) {
      outline = _outline ??= _computeOutline(null);
    } else {
      outline = _computeOutline(predicted);
    }
    canvas.drawPath(
      _outlinePath(outline),
      Paint()
        ..color = fillColor
        ..isAntiAlias = true,
    );
  }

  Float32List _computeOutline(Offset? predicted) {
    final samples = <InkSample>[
      for (var i = 0; i < _length; i++)
        (x: x(i), y: y(i), pressure: pressure(i)),
      if (predicted != null)
        (x: predicted.dx, y: predicted.dy, pressure: pressure(_length - 1)),
    ];
    return Float32List.fromList(
      strokeOutline(
        samples,
        minWidth: minWidth,
        maxWidth: maxWidth,
        minDistance: 0.35 * unit,
      ),
    );
  }
}

/// Closed path through the outline using quadratic curves between
/// midpoints, which rounds off the polygon corners.
Path _outlinePath(Float32List o) {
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
