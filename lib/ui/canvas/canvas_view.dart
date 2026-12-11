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
        kMiddleMouseButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/ui/canvas/ink_buffer.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';
import 'package:waltzjotter/ui/canvas/input/pen_proximity.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/canvas/zoom_indicator.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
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

class _CanvasViewState extends State<CanvasView>
    with SingleTickerProviderStateMixin {
  final _ink = InkBuffer();
  final _camera = ValueNotifier<Camera>(const Camera());
  final _pen = PenProximity();

  ToolSettings _settings = const ToolSettings();

  Size _viewport = Size.zero;
  double _pixelRatio = 1;

  /// Retake a crisp raster once the camera has been still this long.
  static const _settleDelay = Duration(milliseconds: 150);
  Timer? _settleTimer;

  /// Pointer currently drawing or erasing.
  int? _inkPointer;
  bool _erasing = false;

  /// Mouse pointer middle-dragging the page.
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
    if (kAutoCamera) {
      var t = 0.0;
      _autoCamera = Timer.periodic(const Duration(milliseconds: 16), (timer) {
        t += 0.016;
        // Stop after 20 s so memory can be read once the view settles.
        if (t > 20) timer.cancel();
        // Pan in a slow circle; zoom between 50% and 300% every 6 s.
        _pan(Offset(math.cos(t) * 6, math.sin(t * 0.7) * 4));
        final target = math.pow(6, math.sin(t * math.pi / 3)) / 2 + 0.5;
        _zoom(
          Offset(_viewport.width / 2, _viewport.height / 2),
          target / _cam.scale,
        );
      });
    }
  }

  Timer? _autoCamera;

  @override
  void dispose() {
    _settleTimer?.cancel();
    _autoCamera?.cancel();
    _wheelTicker.dispose();
    _camera.dispose();
    _ink.dispose();
    super.dispose();
  }

  void _onSettings(ToolSettings s) => setState(() => _settings = s);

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
        _onInk(e);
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
      return;
    }
    if (e.pointer == _dragPointer) {
      if (e is PointerMoveEvent) {
        _pan(e.localDelta);
      } else if (e is PointerUpEvent || e is PointerCancelEvent) {
        _dragPointer = null;
      }
      return;
    }
    _onInk(e);
  }

  void _onInk(PointerEvent e) {
    final cam = _cam;
    final tool = e.kind == PointerDeviceKind.invertedStylus
        ? InkTool.eraser
        : _settings.tool;
    // Thickness is in screen pixels, so zooming in lets you write finer.
    final eraserRadius = _settings.thicknessOf(InkTool.eraser) / 2;
    final range = e.pressureMax - e.pressureMin;
    final pressure = range > 0 ? (e.pressure - e.pressureMin) / range : 0.5;

    if (e is PointerDownEvent) {
      if (_inkPointer != null) return;
      _inkPointer = e.pointer;
      final page = _toPage(e.localPosition);
      if (tool == InkTool.eraser) {
        _erasing = true;
        _ink
          ..beginErase()
          ..eraseAt(page, eraserRadius / cam.scale);
      } else {
        final w = InkWidths.forTool(tool, _settings.currentThickness);
        _ink.begin(
          InkStroke(
            tool: tool,
            color: _settings.color,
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
      if (e is PointerMoveEvent) {
        final page = _toPage(e.localPosition);
        if (_erasing) {
          _ink.eraseAt(page, eraserRadius / cam.scale);
        } else {
          _ink.extend(page, pressure, e.timeStamp);
        }
      } else if (e is PointerUpEvent || e is PointerCancelEvent) {
        _inkPointer = null;
        if (_erasing) {
          _erasing = false;
          _ink.endErase();
        } else {
          _ink.commit();
        }
      }
    }

    // Eraser outline follows the pen while hovering or erasing.
    final showCursor =
        tool == InkTool.eraser &&
        (e is PointerHoverEvent || (e.down && _erasing));
    _ink.setCursor(showCursor ? e.localPosition : null, eraserRadius);
  }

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
              Positioned(right: 16, top: 16, child: _TopBar(ink: _ink)),
              Positioned(
                left: 16,
                bottom: 16,
                child: ZoomIndicator(camera: _camera, onReset: _resetZoom),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.ink});

  final InkBuffer ink;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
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
    final raster = ink.raster;
    if (raster != null) {
      raster.paint(canvas, cam);
      return;
    }
    final vector = ink.vector;
    if (vector == null) return;
    canvas.save();
    _applyCamera(canvas, cam);
    canvas
      ..drawPicture(vector)
      ..restore();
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

  @override
  void paint(Canvas canvas, Size size) {
    final live = ink.live;
    final s = live.stroke;
    if (s != null) {
      canvas.save();
      _applyCamera(canvas, camera.value);
      s.paint(canvas, predicted: s.predictTip(_lookAhead, _maxPredictPx));
      canvas.restore();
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

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.ink != ink || old.camera != camera;
}
