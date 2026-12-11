part of 'canvas_object.dart';

/// One ink stroke in page coordinates.
///
/// Samples are packed in a [Float32List] as (x, y, pressure, time ms since
/// the first sample), [stride] floats each, instead of one object per
/// value. A stroke is built with [add] while drawing, then [seal]ed; a
/// sealed stroke's outline is computed on first use and cached, so
/// off-screen strokes never pay for it.
final class Stroke extends CanvasObject {
  /// An empty stroke to [add] samples to while drawing.
  Stroke({
    required this.brush,
    required this.color,
    required this.minWidth,
    required this.maxWidth,
    required this.unit,
  }) : shadePressure = null;

  /// A sealed stroke from packed [samples], as loaded from storage or cut
  /// by the eraser. Takes ownership of [samples].
  Stroke.sealed({
    required this.brush,
    required this.color,
    required this.minWidth,
    required this.maxWidth,
    required this.unit,
    required Float32List samples,
    this.shadePressure,
  }) {
    _data = samples;
    _length = samples.length ~/ stride;
    _sealed = true;
    if (_length == 0) return;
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

  /// The shared pressure-to-width model: linear from [min] to [max].
  static double widthBetween(double min, double max, double pressure) =>
      min + (max - min) * pressure.clamp(0.0, 1.0);

  final StrokeBrush brush;

  /// ARGB.
  final int color;

  /// Widths in page units.
  final double minWidth;
  final double maxWidth;

  /// Page units per screen pixel when the stroke was drawn (1 / zoom).
  /// Scales pixel-based tolerances such as smoothing and prediction.
  final double unit;

  /// Pressure that sets a one-shade brush's tone, fixed for eraser pieces
  /// so cutting a stroke does not change its shade. Null means the
  /// stroke's own average.
  final double? shadePressure;

  Float32List _data = Float32List(64 * stride);
  int _length = 0;
  Duration _start = Duration.zero;
  double _pressureSum = 0;

  double _left = 0;
  double _top = 0;
  double _right = 0;
  double _bottom = 0;

  Float32List? _outline;
  bool _sealed = false;

  int get length => _length;
  bool get isSealed => _sealed;

  double x(int i) => _data[i * stride];
  double y(int i) => _data[i * stride + 1];
  double pressure(int i) => _data[i * stride + 2];

  /// Milliseconds since the first sample.
  double timeMs(int i) => _data[i * stride + 3];

  /// Width at sample [i] before speed thinning: an upper bound, used for
  /// hit testing.
  double widthAt(int i) => widthBetween(minWidth, maxWidth, _basePressure(i));

  double _basePressure(int i) => brush.ignoresPressure ? 1 : pressure(i);

  /// Screen pixels per millisecond at which speed thinning is strongest.
  static const double _fastPxPerMs = 3;

  /// How much a fast stroke thins, as a share of its width pressure.
  double get _speedThinning => switch (brush) {
    StrokeBrush.pencil => 0.3,
    StrokeBrush.highlighter => 0.45,
    _ => 0,
  };

  /// Pressure that sets the outline width at each sample: the pen
  /// pressure (or full, for a chisel tip), thinned by smoothed speed for
  /// brushes that skim when moved fast.
  List<double> _widthPressures() {
    final out = List<double>.generate(_length, _basePressure);
    final k = _speedThinning;
    if (k == 0 || _length < 2) return out;
    var speed = 0.0;
    for (var i = 1; i < _length; i++) {
      final dt = timeMs(i) - timeMs(i - 1);
      if (dt > 0) {
        final dx = x(i) - x(i - 1);
        final dy = y(i) - y(i - 1);
        final px = math.sqrt(dx * dx + dy * dy) / unit / dt;
        // Eased so one jittery sample does not pinch the stroke; starts
        // at the first segment's speed so fast strokes do not begin fat.
        speed = i == 1 ? px : speed + (px - speed) * 0.35;
      }
      final thin = 1 - k * (speed / _fastPxPerMs).clamp(0.0, 1.0);
      out[i] *= thin;
      // The first sample has no speed of its own; match the first segment.
      if (i == 1) out[0] *= thin;
    }
    return out;
  }

  /// The packed samples (see [stride]). A view; do not modify.
  Float32List get samples =>
      Float32List.sublistView(_data, 0, _length * stride);

  double get averagePressure =>
      shadePressure ?? (_length == 0 ? 0 : _pressureSum / _length);

  /// Bounds of the sample centres, not allowing for width.
  Bounds get sampleBounds => Bounds(_left, _top, _right, _bottom);

  /// Bounds of the drawn ink, allowing for the widest possible width.
  @override
  Bounds get bounds => sampleBounds.inflate(maxWidth / 2);

  /// Appends a sample. [t] is the event time; stored relative to the first.
  void add(double px, double py, double p, Duration t) {
    assert(!_sealed, 'stroke is sealed');
    if (_length == 0) {
      _start = t;
      _left = _right = px;
      _top = _bottom = py;
    } else {
      _left = math.min(_left, px);
      _right = math.max(_right, px);
      _top = math.min(_top, py);
      _bottom = math.max(_bottom, py);
    }
    if ((_length + 1) * stride > _data.length) {
      _data = Float32List(_data.length * 2)..setAll(0, _data);
    }
    final o = _length * stride;
    _data[o] = px;
    _data[o + 1] = py;
    _data[o + 2] = p;
    _data[o + 3] = (t - _start).inMicroseconds / 1000;
    _length++;
    _pressureSum += p;
  }

  /// Marks the stroke finished and trims the sample buffer to size.
  void seal() {
    if (_sealed) return;
    _sealed = true;
    _data = Float32List.fromList(samples);
  }

  /// A sealed piece of this stroke made from packed [pieceSamples], for the
  /// partial eraser. Keeps this stroke's look, including its shade.
  Stroke piece(Float32List pieceSamples) => Stroke.sealed(
    brush: brush,
    color: color,
    minWidth: minWidth,
    maxWidth: maxWidth,
    unit: unit,
    samples: pieceSamples,
    shadePressure: averagePressure,
  );

  /// A copy in another colour. Copies the samples, because [translate]
  /// works in place and the original stays in the undo history.
  Stroke withColor(int newColor) => Stroke.sealed(
    brush: brush,
    color: newColor,
    minWidth: minWidth,
    maxWidth: maxWidth,
    unit: unit,
    samples: Float32List.fromList(samples),
    shadePressure: shadePressure,
  );

  @override
  void translate(double dx, double dy) {
    for (var i = 0; i < _length; i++) {
      _data[i * stride] += dx;
      _data[i * stride + 1] += dy;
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

  @override
  Stroke transformed(Similarity t) {
    assert(_sealed, 'transform a finished stroke');
    final out = Float32List.fromList(samples);
    for (var i = 0; i < _length; i++) {
      final p = t.apply(x(i), y(i));
      out[i * stride] = p.x;
      out[i * stride + 1] = p.y;
    }
    return Stroke.sealed(
      brush: brush,
      color: color,
      minWidth: minWidth * t.scale,
      maxWidth: maxWidth * t.scale,
      unit: unit * t.scale,
      samples: out,
      shadePressure: shadePressure,
    );
  }

  /// True if the stroke passes within [radius] of ([px], [py]), allowing
  /// for width. Tests segments, not just samples, so fast sparse strokes
  /// still hit.
  bool hit(double px, double py, double radius) {
    if (_length == 0 || !bounds.inflate(radius).contains(px, py)) {
      return false;
    }
    if (_length == 1) {
      final dx = x(0) - px;
      final dy = y(0) - py;
      final reach = radius + widthAt(0) / 2;
      return dx * dx + dy * dy <= reach * reach;
    }
    for (var i = 1; i < _length; i++) {
      final ax = x(i - 1);
      final ay = y(i - 1);
      final abx = x(i) - ax;
      final aby = y(i) - ay;
      final len2 = abx * abx + aby * aby;
      final t = len2 == 0
          ? 0.0
          : (((px - ax) * abx + (py - ay) * aby) / len2).clamp(0.0, 1.0);
      final dx = ax + abx * t - px;
      final dy = ay + aby * t - py;
      final width = widthAt(i - 1) + (widthAt(i) - widthAt(i - 1)) * t;
      final reach = radius + width / 2;
      if (dx * dx + dy * dy <= reach * reach) return true;
    }
    return false;
  }

  /// Linear extrapolation from the velocity over the last few samples,
  /// capped at [maxScreenPx] screen pixels.
  ({double x, double y})? predictTip(Duration lookAhead, double maxScreenPx) {
    final n = _length;
    if (n < 3) return null;
    final a = n - 3;
    final dtMs = timeMs(n - 1) - timeMs(a);
    if (dtMs <= 0) return null;
    final ms = lookAhead.inMicroseconds / 1000;
    var ax = (x(n - 1) - x(a)) / dtMs * ms;
    var ay = (y(n - 1) - y(a)) / dtMs * ms;
    final d = math.sqrt(ax * ax + ay * ay);
    final cap = maxScreenPx * unit;
    if (d > cap) {
      ax = ax / d * cap;
      ay = ay / d * cap;
    }
    return (x: x(n - 1) + ax, y: y(n - 1) + ay);
  }

  /// The stroke's filled outline as flat coordinates `[x0, y0, ...]`.
  /// [tip] extends it towards where the pen is heading. Cached once sealed
  /// (without a tip). Needs at least one sample.
  Float32List outline({({double x, double y})? tip}) {
    if (tip == null && _sealed) return _outline ??= _computeOutline(null);
    return _computeOutline(tip);
  }

  Float32List _computeOutline(({double x, double y})? tip) {
    final p = _widthPressures();
    final input = <InkSample>[
      for (var i = 0; i < _length; i++) (x: x(i), y: y(i), pressure: p[i]),
      if (tip != null) (x: tip.x, y: tip.y, pressure: p[_length - 1]),
    ];
    return Float32List.fromList(
      strokeOutline(
        input,
        minWidth: minWidth,
        maxWidth: maxWidth,
        minDistance: 0.35 * unit,
      ),
    );
  }
}
