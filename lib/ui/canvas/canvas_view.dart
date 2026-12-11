import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerCancelEvent,
        PointerHoverEvent,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent,
        PointerScrollEvent,
        PointerSignalEvent,
        PointerUpEvent,
        kMiddleMouseButton,
        kPrimaryButton;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/ink_buffer.dart';
import 'package:waltzjotter/ui/canvas/input/pen_proximity.dart';
import 'package:waltzjotter/ui/canvas/live_ink.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/canvas/zoom_indicator.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/dev/frame_stats.dart';
import 'package:waltzjotter/ui/dev/synthetic_ink.dart';
import 'package:waltzjotter/ui/palette/tool_palette.dart';

/// Infinite canvas page with pan, zoom, undo and redo.
///
/// Input routing: stylus draws, the pen's eraser end erases, touch pans and
/// pinch-zooms (ignored while the pen is near), trackpad pans and pinches,
/// mouse wheel zooms to the cursor, middle-drag pans, left mouse draws.
class CanvasView extends StatefulWidget {
  const CanvasView({super.key});

  @override
  State<CanvasView> createState() => _CanvasViewState();
}

class _CanvasViewState extends State<CanvasView> with TickerProviderStateMixin {
  final _ink = InkBuffer();
  final _camera = ValueNotifier<Camera>(const Camera());
  final _pen = PenProximity();

  ToolSettings _settings = const ToolSettings();

  Size _viewport = Size.zero;
  double _pixelRatio = 1;

  /// Retake a crisp raster once the camera has been still this long.
  static const _settleDelay = Duration(milliseconds: 150);
  Timer? _settleTimer;

  /// Pointer currently drawing, erasing or lassoing, and its tool.
  int? _inkPointer;
  InkTool _gestureTool = InkTool.pen;

  /// Pointer panning the page: mouse middle-drag or pen barrel button.
  int? _dragPointer;

  /// Active touch points (screen coordinates), for pan and pinch.
  final Map<int, Offset> _touches = {};

  /// Cumulative trackpad scale at the previous pan-zoom update.
  double _trackpadScale = 1;

  /// Mouse wheel: zoom factor per logical pixel of scroll, eased in over a
  /// few frames so each notch glides instead of jumping.
  static const double _wheelZoomRate = 0.0025;
  static const double _wheelEase = 0.3;
  late final _wheelTicker = createTicker(_onWheelTick);
  double _wheelPending = 1;
  Offset _wheelFocal = Offset.zero;

  Camera get _cam => _camera.value;

  @override
  void initState() {
    super.initState();
    _camera.addListener(_onCameraChanged);
    if (kSyntheticStrokes > 0) _ink.load(syntheticStrokes(kSyntheticStrokes));
    if (kAutoCamera) _startAutoCamera();
  }

  /// Profiling only: pans in a slow circle and zooms between about 60% and
  /// 350% once per frame for 20 s, then writes frame stats.
  void _startAutoCamera() {
    final stats = FrameStats()..start();
    var last = Duration.zero;
    _autoCamera = createTicker((elapsed) {
      final t = elapsed.inMicroseconds / 1e6;
      if (t > 20) {
        _autoCamera?.stop();
        stats.stopAndWrite(
          'auto camera 20 s, $kSyntheticStrokes strokes, '
          'viewport ${_viewport.width.round()}x${_viewport.height.round()} '
          '@${_pixelRatio}x',
        );
        return;
      }
      final dt = (elapsed - last).inMicroseconds / 16000;
      last = elapsed;
      _pan(Offset(math.cos(t) * 6 * dt, math.sin(t * 0.7) * 4 * dt));
      final target = math.pow(6, math.sin(t * math.pi / 3)) / 2 + 0.5;
      _zoom(
        Offset(_viewport.width / 2, _viewport.height / 2),
        target / _cam.scale,
      );
    });
    unawaited(_autoCamera!.start());
  }

  Ticker? _autoCamera;

  @override
  void dispose() {
    _settleTimer?.cancel();
    _autoCamera?.dispose();
    _wheelTicker.dispose();
    _camera.dispose();
    _ink.dispose();
    super.dispose();
  }

  void _onSettings(ToolSettings s) {
    if (s.tool != InkTool.lasso) _ink.clearSelection();
    setState(() => _settings = s);
  }

  // Camera.

  void _onCameraChanged() {
    _syncView();
    _settleTimer?.cancel();
    _settleTimer = Timer(_settleDelay, _ink.settle);
  }

  void _syncView() {
    if (_viewport.isEmpty) return;
    _ink.setView(_cam, _viewport, _pixelRatio);
  }

  Offset _toPage(Offset screen) {
    final p = _cam.toPage(screen.dx, screen.dy);
    return Offset(p.x, p.y);
  }

  void _pan(Offset delta) => _camera.value = _cam.panBy(delta.dx, delta.dy);

  void _zoom(Offset focal, double factor) =>
      _camera.value = _cam.zoomAt(focal.dx, focal.dy, factor);

  void _resetZoom() {
    _wheelTicker.stop();
    _wheelPending = 1;
    _camera.value = _cam.zoomTo(_viewport.width / 2, _viewport.height / 2, 1);
  }

  // Pointer routing.

  void _onPointer(PointerEvent e) {
    switch (e.kind) {
      case PointerDeviceKind.stylus:
      case PointerDeviceKind.invertedStylus:
        _pen.penEvent(e.timeStamp, down: e.down);
        _touches.clear(); // pen takes over from any touch gesture
        if (e is PointerDownEvent &&
            _barrelHeld(e) &&
            _settings.penButton == PenButtonAction.pan &&
            _inkPointer == null) {
          _dragPointer = e.pointer;
        }
        if (e.pointer == _dragPointer) {
          _onDrag(e);
        } else {
          _onInk(e);
        }
      case PointerDeviceKind.touch:
        _onTouch(e);
      case PointerDeviceKind.mouse:
        _onMouse(e);
      case PointerDeviceKind.trackpad:
      case PointerDeviceKind.unknown:
        break;
    }
  }

  void _onMouse(PointerEvent e) {
    // Windows emulates mouse events after a pen lift; ignore them unless
    // this mouse is already mid-action.
    final busy = e.pointer == _inkPointer || e.pointer == _dragPointer;
    if (!busy && _pen.isNear(e.timeStamp)) return;

    if (e is PointerDownEvent && (e.buttons & kMiddleMouseButton) != 0) {
      _dragPointer = e.pointer;
    }
    if (e.pointer == _dragPointer) {
      _onDrag(e);
      return;
    }
    _onInk(e);
  }

  /// Pans the page with a mouse middle-drag or the pen's barrel button.
  void _onDrag(PointerEvent e) {
    if (e is PointerMoveEvent) {
      _pan(e.localDelta);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _dragPointer = null;
    }
  }

  /// True while the pen's barrel button is held. Any stylus button other
  /// than tip contact counts, so the exact bit the pen uses does not matter.
  bool _barrelHeld(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus && (e.buttons & ~kPrimaryButton) != 0;

  /// The tool this event acts with: the eraser end always erases, and the
  /// barrel button can stand in for the eraser or lasso.
  InkTool _toolFor(PointerEvent e) {
    if (e.kind == PointerDeviceKind.invertedStylus) return InkTool.eraser;
    if (_barrelHeld(e)) {
      switch (_settings.penButton) {
        case PenButtonAction.erase:
          return InkTool.eraser;
        case PenButtonAction.lasso:
          return InkTool.lasso;
        case PenButtonAction.pan:
          break;
      }
    }
    return _settings.tool;
  }

  void _onInk(PointerEvent e) {
    final cam = _cam;
    // A gesture keeps the tool it started with, even if the barrel button
    // is released halfway.
    final tool = e.pointer == _inkPointer ? _gestureTool : _toolFor(e);
    // Thickness is in screen pixels, so zooming in lets you write finer.
    final eraserRadius = _settings.thicknessOf(InkTool.eraser) / 2;
    final range = e.pressureMax - e.pressureMin;
    // Devices without pressure (mouse) report a constant; skip the curve.
    final pressure = range > 0
        ? _settings.pressureCurve.apply((e.pressure - e.pressureMin) / range)
        : 0.5;

    if (e is PointerDownEvent) {
      if (_inkPointer != null) return;
      _inkPointer = e.pointer;
      _gestureTool = tool;
      final page = _toPage(e.localPosition);
      switch (tool) {
        case InkTool.eraser:
          _ink
            ..beginErase(_settings.eraserMode)
            ..eraseAt(page, eraserRadius / cam.scale);
        case InkTool.lasso:
          if (_ink.selectionContains(page, _selectionSlop / cam.scale)) {
            _moveStart = page;
            _ink.beginMove();
          } else {
            _moveStart = null;
            _ink.beginLasso(e.localPosition);
          }
        case InkTool.pen:
        case InkTool.pencil:
          final w = InkWidths.forTool(tool, _settings.thicknessOf(tool));
          _ink.begin(
            Stroke(
              brush: tool == InkTool.pencil
                  ? StrokeBrush.pencil
                  : StrokeBrush.pen,
              color: _settings.color.toARGB32(),
              minWidth: w.min / cam.scale,
              maxWidth: w.max / cam.scale,
              unit: 1 / cam.scale,
            ),
            page,
            pressure,
            e.timeStamp,
          );
      }
    } else if (e.pointer == _inkPointer) {
      final ended = e is PointerUpEvent || e is PointerCancelEvent;
      if (ended) _inkPointer = null;
      final page = _toPage(e.localPosition);
      switch (tool) {
        case InkTool.eraser:
          if (e is PointerMoveEvent) {
            _ink.eraseAt(page, eraserRadius / cam.scale);
          } else if (ended) {
            _ink.endErase();
          }
        case InkTool.lasso:
          final start = _moveStart;
          if (start != null) {
            if (e is PointerMoveEvent) {
              _ink.moveSelection(page - start);
            } else if (ended) {
              _ink.endMove();
            }
          } else if (e is PointerMoveEvent) {
            _ink.extendLasso(e.localPosition);
          } else if (ended) {
            _ink.endLasso(_toPage);
          }
        case InkTool.pen:
        case InkTool.pencil:
          if (e is PointerMoveEvent) {
            _ink.extend(page, pressure, e.timeStamp);
          } else if (ended) {
            _ink.commit();
          }
      }
    }

    // Eraser outline follows the pen while hovering or erasing.
    final erasingNow = _inkPointer != null && _gestureTool == InkTool.eraser;
    final showCursor =
        tool == InkTool.eraser &&
        (e is PointerHoverEvent || (e.down && erasingNow));
    _ink.setCursor(showCursor ? e.localPosition : null, eraserRadius);
  }

  /// Screen pixels around the selection that still count as grabbing it.
  static const double _selectionSlop = 8;

  /// Lasso drag start in page coordinates when moving the selection.
  Offset? _moveStart;

  void _onTouch(PointerEvent e) {
    if (e is PointerDownEvent) {
      // Palm rejection: touch never draws, and is ignored near the pen.
      if (_pen.isNear(e.timeStamp) || _inkPointer != null) return;
      _touches[e.pointer] = e.localPosition;
      return;
    }
    if (!_touches.containsKey(e.pointer)) return;
    if (e is PointerMoveEvent) {
      final before = _touchGesture();
      _touches[e.pointer] = e.localPosition;
      final after = _touchGesture();
      _pan(after.focal - before.focal);
      if (before.span > 1 && after.span > 1) {
        _zoom(after.focal, after.span / before.span);
      }
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _touches.remove(e.pointer);
    }
  }

  /// Centroid of the touches and their mean distance from it.
  ({Offset focal, double span}) _touchGesture() {
    var focal = Offset.zero;
    for (final p in _touches.values) {
      focal += p;
    }
    focal /= _touches.length.toDouble();
    if (_touches.length < 2) return (focal: focal, span: 0);
    var span = 0.0;
    for (final p in _touches.values) {
      span += (p - focal).distance;
    }
    return (focal: focal, span: span / _touches.length);
  }

  void _onPanZoomStart(PointerPanZoomStartEvent e) => _trackpadScale = 1;

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    _pan(e.localPanDelta);
    final factor = e.scale / _trackpadScale;
    _trackpadScale = e.scale;
    // The cursor stays put during a trackpad pinch, so zoom about it.
    if (factor != 1) _zoom(e.localPosition, factor);
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (event) {
      final s = event as PointerScrollEvent;
      if (s.scrollDelta.dy != 0) {
        _wheelPending *= math.exp(-s.scrollDelta.dy * _wheelZoomRate);
        _wheelFocal = s.localPosition;
        if (!_wheelTicker.isActive) unawaited(_wheelTicker.start());
      }
      if (s.scrollDelta.dx != 0) _pan(Offset(-s.scrollDelta.dx, 0));
    });
  }

  void _onWheelTick(Duration _) {
    final remaining = math.log(_wheelPending);
    if (remaining.abs() < 0.002) {
      _zoom(_wheelFocal, _wheelPending);
      _wheelPending = 1;
      _wheelTicker.stop();
      return;
    }
    final step = math.exp(remaining * _wheelEase);
    _wheelPending /= step;
    _zoom(_wheelFocal, step);
  }

  /// Floating Delete pill above the selection. Hidden while dragging.
  Widget _selectionActions() {
    final bounds = _ink.selectionBounds.value;
    // Must stay Positioned: a non-positioned Stack child sizes the whole
    // Stack, and a zero-size one collapses the canvas.
    if (bounds == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    final tl = _cam.toScreen(bounds.left, bounds.top);
    final br = _cam.toScreen(bounds.right, bounds.bottom);
    final centreX = (tl.x + br.x) / 2;
    // Above the selection, or below it if it would leave the window.
    final above = tl.y - 52;
    final top = above >= 8 ? above : br.y + 12;
    // A wide slot centred on the selection; the pill sizes itself inside.
    return Positioned(
      left: centreX - 120,
      top: top,
      width: 240,
      child: Center(
        child: Material(
          color: AppColors.ink,
          shape: const StadiumBorder(),
          elevation: 3,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: _ink.deleteSelection,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline, size: 18, color: AppColors.chrome),
                  SizedBox(width: 6),
                  Text(
                    'Delete',
                    style: TextStyle(
                      color: AppColors.chrome,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    if (viewport != _viewport || pixelRatio != _pixelRatio) {
      _viewport = viewport;
      _pixelRatio = pixelRatio;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncView();
      });
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            _ink.undo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            _ink.redo,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): _ink.redo,
        const SingleActivator(LogicalKeyboardKey.delete): _ink.deleteSelection,
        const SingleActivator(LogicalKeyboardKey.backspace):
            _ink.deleteSelection,
        const SingleActivator(LogicalKeyboardKey.escape): _ink.clearSelection,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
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
                  onPointerPanZoomStart: _onPanZoomStart,
                  onPointerPanZoomUpdate: _onPanZoomUpdate,
                  onPointerSignal: _onSignal,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _CommittedPainter(_ink, _camera),
                        ),
                      ),
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _LivePainter(_ink, _camera),
                        ),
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
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: 16,
                child: _TopBar(
                  ink: _ink,
                  settings: _settings,
                  onSettings: _onSettings,
                ),
              ),
              Positioned(
                left: 16,
                bottom: 16,
                child: ZoomIndicator(camera: _camera, onReset: _resetZoom),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([_ink.selectionBounds, _camera]),
                builder: (context, _) => _selectionActions(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.ink,
    required this.settings,
    required this.onSettings,
  });

  final InkBuffer ink;
  final ToolSettings settings;
  final ValueChanged<ToolSettings> onSettings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        PopupMenuButton<ToolSettings>(
          tooltip: 'Pen settings',
          icon: const Icon(Icons.tune),
          onSelected: onSettings,
          itemBuilder: (context) => [
            for (final c in PressureCurve.values)
              CheckedPopupMenuItem(
                value: settings.withPressureCurve(c),
                checked: c == settings.pressureCurve,
                child: Text(switch (c) {
                  PressureCurve.light => 'Pressure: light touch',
                  PressureCurve.normal => 'Pressure: normal',
                  PressureCurve.firm => 'Pressure: firm',
                }),
              ),
            const PopupMenuDivider(),
            for (final a in PenButtonAction.values)
              CheckedPopupMenuItem(
                value: settings.withPenButton(a),
                checked: a == settings.penButton,
                child: Text(switch (a) {
                  PenButtonAction.erase => 'Pen button: erase',
                  PenButtonAction.pan => 'Pen button: pan',
                  PenButtonAction.lasso => 'Pen button: lasso',
                }),
              ),
          ],
        ),
        const SizedBox(width: 4),
        DecoratedBox(
          decoration: const ShapeDecoration(
            color: AppColors.chrome,
            shape: StadiumBorder(
              side: BorderSide(color: AppColors.chromeBorder),
            ),
          ),
          child: ValueListenableBuilder(
            valueListenable: ink.history,
            builder: (context, h, _) => Row(
              children: [
                IconButton(
                  tooltip: 'Undo (Ctrl+Z)',
                  icon: const Icon(Icons.undo),
                  onPressed: h.undo ? ink.undo : null,
                ),
                IconButton(
                  tooltip: 'Redo (Ctrl+Y)',
                  icon: const Icon(Icons.redo),
                  onPressed: h.redo ? ink.redo : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(onPressed: ink.clear, child: const Text('Clear')),
      ],
    );
  }
}

void _applyCamera(Canvas canvas, Camera cam) {
  canvas
    ..translate(cam.x, cam.y)
    ..scale(cam.scale);
}

class _CommittedPainter extends CustomPainter {
  _CommittedPainter(this.ink, this.camera)
    : super(repaint: Listenable.merge([ink, camera]));

  final InkBuffer ink;
  final ValueNotifier<Camera> camera;

  @override
  void paint(Canvas canvas, Size size) {
    final cam = camera.value;
    ink.raster?.paint(canvas, cam);
  }

  @override
  bool shouldRepaint(_CommittedPainter old) =>
      old.ink != ink || old.camera != camera;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.ink, this.camera)
    : super(repaint: Listenable.merge([ink.live, camera]));

  final InkBuffer ink;
  final ValueNotifier<Camera> camera;

  static const _lookAhead = Duration(milliseconds: 24);
  static const double _maxPredictPx = 24;

  static final _selectionLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = AppColors.accent;

  @override
  void paint(Canvas canvas, Size size) {
    final live = ink.live;
    final cam = camera.value;

    final selected = live.selected;
    if (selected.isNotEmpty) _paintSelection(canvas, cam, live);

    final s = live.stroke;
    if (s != null) {
      canvas.save();
      _applyCamera(canvas, cam);
      paintStroke(canvas, s, tip: s.predictTip(_lookAhead, _maxPredictPx));
      canvas.restore();
    }

    final loop = live.lasso;
    if (loop != null && loop.length > 1) {
      final path = Path()..addPolygon(loop, true);
      canvas
        ..drawPath(path, Paint()..color = const Color(0x140A84FF))
        ..drawPath(path, _selectionLine);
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

  /// Selected strokes (offset while dragging) and a dashed frame round them.
  void _paintSelection(Canvas canvas, Camera cam, LiveInk live) {
    final offset = live.selectionOffset;
    var bounds = live.selected.first.bounds;
    canvas.save();
    _applyCamera(canvas, cam);
    canvas.translate(offset.dx, offset.dy);
    for (final s in live.selected) {
      paintStroke(canvas, s);
      bounds = bounds.union(s.bounds);
    }
    canvas.restore();

    final tl = cam.toScreen(bounds.left + offset.dx, bounds.top + offset.dy);
    final br = cam.toScreen(
      bounds.right + offset.dx,
      bounds.bottom + offset.dy,
    );
    final frame = Rect.fromLTRB(tl.x, tl.y, br.x, br.y).inflate(6);
    _dashedRect(canvas, frame, _selectionLine);
  }

  static void _dashedRect(Canvas canvas, Rect r, Paint paint) {
    const dash = 6.0;
    const gap = 4.0;
    void line(Offset a, Offset b) {
      final length = (b - a).distance;
      final dir = (b - a) / length;
      for (var d = 0.0; d < length; d += dash + gap) {
        canvas.drawLine(
          a + dir * d,
          a + dir * math.min(d + dash, length),
          paint,
        );
      }
    }

    line(r.topLeft, r.topRight);
    line(r.topRight, r.bottomRight);
    line(r.bottomRight, r.bottomLeft);
    line(r.bottomLeft, r.topLeft);
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.ink != ink || old.camera != camera;
}
