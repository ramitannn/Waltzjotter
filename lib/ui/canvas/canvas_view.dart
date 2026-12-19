import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat, PointMode, PointerDeviceKind;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';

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
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MissingPluginException, PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/data/services/handwriting.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/geometry/ruler.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/ui/canvas/ink_buffer.dart';
import 'package:waltzjotter/ui/canvas/input/pen_proximity.dart';
import 'package:waltzjotter/ui/canvas/live_ink.dart';
import 'package:waltzjotter/ui/canvas/painting/canvas_images.dart';
import 'package:waltzjotter/ui/canvas/painting/object_painting.dart';
import 'package:waltzjotter/ui/canvas/painting/page_render.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';
import 'package:waltzjotter/ui/canvas/selection_frame.dart';
import 'package:waltzjotter/ui/canvas/shortcuts_sheet.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/canvas/zoom_indicator.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/dev/frame_stats.dart';
import 'package:waltzjotter/ui/dev/synthetic_ink.dart';
import 'package:waltzjotter/ui/palette/color_picker_panel.dart';
import 'package:waltzjotter/ui/palette/tool_palette.dart';

/// Infinite canvas page with pan, zoom, undo and redo.
///
/// Input routing: stylus draws, the pen's eraser end erases, touch pans and
/// pinch-zooms (ignored while the pen is near), trackpad pans and pinches,
/// mouse wheel zooms to the cursor, middle-drag pans, left mouse draws.
/// With the ruler shown, touch or mouse on it moves and turns it, and
/// strokes started near an edge draw straight along it.
class CanvasView extends StatefulWidget {
  const CanvasView({
    super.key,
    this.page,
    this.onEdited,
    this.header,
    this.onSaveImage,
    this.grid,
    this.paletteSide,
    this.sheets,
    this.pressureCurve,
    this.penButton,
    this.prediction,
  });

  /// The page to edit; a new empty one when null.
  final PageContent? page;

  /// Called after every edit, undo and redo.
  final VoidCallback? onEdited;

  /// Shown top left, e.g. a back button and the page title.
  final Widget? header;

  /// Stores a picture (PNG, JPEG, GIF or WebP bytes) and returns its image
  /// id. Null disables inserting images.
  final String Function(Uint8List bytes)? onSaveImage;

  /// Page background ('none', 'dots', 'squares', 'lines') and palette
  /// side ('right', 'left'), shared with the saved preferences. A view
  /// setting kept only while open when null.
  final ValueNotifier<String>? grid;
  final ValueNotifier<String>? paletteSide;

  /// A4 sheet guide: 'portrait', 'landscape' or 'off' (see `pagePdf`).
  final ValueNotifier<String>? sheets;

  /// Pen tuning shared with the saved preferences: `PressureCurve` and
  /// `PenButtonAction` names, prediction 'on' or 'off'. Defaults when null.
  final ValueNotifier<String>? pressureCurve;
  final ValueNotifier<String>? penButton;
  final ValueNotifier<String>? prediction;

  @override
  State<CanvasView> createState() => _CanvasViewState();
}

class _CanvasViewState extends State<CanvasView> with TickerProviderStateMixin {
  late final _ink = InkBuffer(page: widget.page);
  final _camera = ValueNotifier<Camera>(const Camera());
  final _pen = PenProximity();

  late ToolSettings _settings = ToolSettings(
    pressureCurve: PressureCurve.values.byName(
      widget.pressureCurve?.value ?? 'normal',
    ),
    penButton: PenButtonAction.values.byName(
      widget.penButton?.value ?? 'erase',
    ),
    prediction: widget.prediction?.value != 'off',
  );

  /// Palette dock side, and its offset while being dragged.
  late final _paletteSide = widget.paletteSide ?? ValueNotifier('right');
  bool get _paletteLeft => _paletteSide.value == 'left';
  Offset _paletteDrag = Offset.zero;
  bool _pickerOpen = false;

  Size _viewport = Size.zero;
  double _pixelRatio = 1;

  /// Retake a crisp raster once the camera has been still this long.
  static const _settleDelay = Duration(milliseconds: 150);
  Timer? _settleTimer;

  /// Holding the pen this still for this long snaps the stroke to a shape.
  static const _holdDelay = Duration(milliseconds: 500);
  static const _holdSlop = 4.0; // screen pixels
  Timer? _holdTimer;
  Offset _holdAt = Offset.zero;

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
    // Profiling strokes must never be saved into a real page.
    if (kSyntheticStrokes == 0) _ink.revision.addListener(_onEdited);
  }

  void _onEdited() => widget.onEdited?.call();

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
    _holdTimer?.cancel();
    _autoCamera?.dispose();
    _wheelTicker.dispose();
    _camera.dispose();
    _ruler.dispose();
    _editText.dispose();
    _editFocus.dispose();
    _canvasFocus.dispose();
    _ink.dispose();
    super.dispose();
  }

  void _onSettings(ToolSettings s) {
    if (s.tool != InkTool.lasso) _ink.clearSelection();
    widget.pressureCurve?.value = s.pressureCurve.name;
    widget.penButton?.value = s.penButton.name;
    widget.prediction?.value = s.prediction ? 'on' : 'off';
    setState(() {
      _settings = s;
      if (!s.tool.draws) _pickerOpen = false;
    });
  }

  void _onPaletteDrag(Offset delta) {
    _pickerOpen = false;
    setState(() => _paletteDrag += delta);
  }

  /// Docks the palette to the side its centre was dropped nearer to.
  void _onPaletteDragEnd() {
    // The docked palette's centre is about 50 px in from its edge.
    const inset = 50.0;
    final x = _paletteLeft
        ? inset + _paletteDrag.dx
        : _viewport.width - inset + _paletteDrag.dx;
    setState(() {
      _paletteSide.value = x < _viewport.width / 2 ? 'left' : 'right';
      _paletteDrag = Offset.zero;
    });
  }

  void _closePicker() {
    if (_pickerOpen) setState(() => _pickerOpen = false);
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

  void _zoomStep(double factor) {
    _wheelTicker.stop();
    _wheelPending = 1;
    _zoom(Offset(_viewport.width / 2, _viewport.height / 2), factor);
  }

  /// Frames everything on the page, never zooming in past 100%.
  void _showAll() {
    final objects = _ink.page.objects;
    if (objects.isEmpty || _viewport.isEmpty) return _resetZoom();
    _wheelTicker.stop();
    _wheelPending = 1;
    final b = objects.map((o) => o.bounds).reduce((a, c) => a.union(c));
    const pad = 48.0;
    final scale = math
        .min(
          (_viewport.width - pad * 2) / math.max(b.width, 1),
          (_viewport.height - pad * 2) / math.max(b.height, 1),
        )
        .clamp(Camera.minScale, 1.0);
    _camera.value = Camera(
      x: _viewport.width / 2 - (b.left + b.width / 2) * scale,
      y: _viewport.height / 2 - (b.top + b.height / 2) * scale,
      scale: scale,
    );
  }

  // Ruler.

  /// Screen-fixed ruler, or null when hidden.
  final _ruler = ValueNotifier<Ruler?>(null);

  /// Pointers (touch or mouse) dragging the ruler, and where the current
  /// drag started: the ruler then and those pointers' positions then.
  final Map<int, Offset> _rulerPointers = {};
  Map<int, Offset> _rulerDragFrom = const {};
  Ruler? _rulerAtDragStart;

  /// Screen pixels outside an edge where a stroke still snaps to it.
  static const double _snapReach = 24;

  /// Edge the stroke in progress snaps to, and half its width in pixels.
  int? _snapEdge;
  double _snapGap = 0;

  /// Background behind the page; never in PDF or thumbnails.
  late final _grid = widget.grid ?? ValueNotifier('none');
  late final _sheets = widget.sheets ?? ValueNotifier('off');

  void _toggleRuler() {
    _rulerPointers.clear();
    _ruler.value = _ruler.value == null
        ? Ruler(x: _viewport.width / 2, y: _viewport.height / 2)
        : null;
    setState(() {});
  }

  /// Handles [e] if it moves the ruler: a touch or left mouse press on it,
  /// or a second touch while one already holds it.
  bool _onRulerPointer(PointerEvent e) {
    final r = _ruler.value;
    final p = e.localPosition;
    if (e is PointerDownEvent) {
      if (r == null) return false;
      if (_rulerPointers.isEmpty && !r.contains(p.dx, p.dy)) return false;
      if (_rulerPointers.length < 2) {
        _rulerPointers[e.pointer] = p;
        _restartRulerDrag();
      }
      return true;
    }
    if (!_rulerPointers.containsKey(e.pointer)) return false;
    if (e is PointerMoveEvent) {
      _rulerPointers[e.pointer] = p;
      _dragRuler();
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _rulerPointers.remove(e.pointer);
      _restartRulerDrag();
    }
    return true;
  }

  void _restartRulerDrag() {
    _rulerAtDragStart = _ruler.value;
    _rulerDragFrom = Map.of(_rulerPointers);
  }

  /// One pointer moves the ruler; two also turn it.
  void _dragRuler() {
    final start = _rulerAtDragStart;
    if (start == null || _rulerPointers.isEmpty) return;
    final ids = _rulerPointers.keys.toList();
    Offset mid(Map<int, Offset> m) =>
        ids.length == 1 ? m[ids[0]]! : (m[ids[0]]! + m[ids[1]]!) / 2;
    final from = mid(_rulerDragFrom);
    final to = mid(_rulerPointers);
    final turn = ids.length == 1
        ? 0.0
        : (_rulerPointers[ids[1]]! - _rulerPointers[ids[0]]!).direction -
              (_rulerDragFrom[ids[1]]! - _rulerDragFrom[ids[0]]!).direction;
    _ruler.value = start.transformed(
      (x: from.dx, y: from.dy),
      (x: to.dx, y: to.dy),
      turn,
    );
  }

  /// Where a drawing pointer at [screen] puts ink: on the ruler edge the
  /// stroke started near, if any.
  Offset _inkPoint(Offset screen) {
    final r = _ruler.value;
    final edge = _snapEdge;
    if (r == null || edge == null) return _toPage(screen);
    final p = r.snap(screen.dx, screen.dy, edge, _snapGap);
    return _toPage(Offset(p.x, p.y));
  }

  // Pointer routing.

  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent) {
      _closePicker();
      _endEdit();
      _takeFocus();
    }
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
    final pressOnRuler =
        e is PointerDownEvent && (e.buttons & kPrimaryButton) != 0;
    if ((pressOnRuler || e is! PointerDownEvent) &&
        e.pointer != _inkPointer &&
        _onRulerPointer(e)) {
      return;
    }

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

  /// Restarts the hold-to-snap clock with the pen at [at].
  void _hold(Offset at) {
    _holdAt = at;
    _holdTimer?.cancel();
    // Strokes along the ruler are already straight.
    if (_snapEdge != null) return;
    _holdTimer = Timer(_holdDelay, _ink.snapLive);
  }

  void _onInk(PointerEvent e) {
    final cam = _cam;
    // A gesture keeps the tool it started with, even if the barrel button
    // is released halfway.
    final tool = e.pointer == _inkPointer ? _gestureTool : _toolFor(e);
    // Brush thickness is in page units, so ink is the same size at any
    // zoom. The eraser stays screen-sized, like its cursor.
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
          _moveStart = null;
          _frameDrag = null;
          _tapOnSelection = false;
          _downAt = e.localPosition;
          final handle = _ink.hasSelection
              ? handleAt(
                  e.localPosition,
                  selectionFrame(_ink.selected),
                  cam,
                  _handleReach,
                )
              : null;
          final slop = _selectionSlop / cam.scale;
          if (handle != null) {
            _frameDrag = (handle: handle, from: page);
          } else if (_ink.selectionContains(page, slop)) {
            _tapOnSelection = true;
            _moveStart = page;
            _ink.beginMove();
          } else if (_ink.hitObject(page, slop) case final hit?) {
            // Press on an object: select it and drag it straight away.
            _ink.select(_ink.withInkOn(hit));
            _moveStart = page;
            _ink.beginMove();
          } else {
            _ink.beginLasso(e.localPosition);
          }
        case InkTool.pen ||
            InkTool.marker ||
            InkTool.highlighter ||
            InkTool.pencil ||
            InkTool.crayon:
          final w = InkWidths.forTool(tool, _settings.thicknessOf(tool));
          final at = e.localPosition;
          _snapEdge = _ruler.value?.edgeNear(at.dx, at.dy, _snapReach);
          _snapGap = w.max * cam.scale / 2;
          _ink.begin(
            Stroke(
              brush: tool.brush!,
              color: _settings.colorOf(tool).toARGB32(),
              minWidth: w.min,
              maxWidth: w.max,
              // Screen-pixel tolerances (smoothing, prediction) still
              // follow the zoom.
              unit: 1 / cam.scale,
            ),
            _inkPoint(at),
            pressure,
            e.timeStamp,
          );
          _hold(at);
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
          final drag = _frameDrag;
          if (drag != null) {
            if (e is PointerMoveEvent) {
              _ink.previewSelection(switch (drag.handle) {
                FrameHandle.resize => resizedCopies(_ink.selected, page),
                FrameHandle.rotate => rotatedCopies(
                  _ink.selected,
                  drag.from,
                  page,
                ),
              });
            } else if (ended) {
              _frameDrag = null;
              final preview = _ink.live.preview;
              if (preview != null) {
                _ink.replaceSelection(preview);
              } else {
                _ink.previewSelection(null);
              }
            }
          } else if (start != null) {
            if (e is PointerMoveEvent) {
              _ink.moveSelection(page - start);
            } else if (ended) {
              _ink.endMove();
              // A tap on an already selected note or text edits it.
              final tap = (e.localPosition - _downAt).distance < 4;
              if (tap && _tapOnSelection && e is PointerUpEvent) {
                if (_ink.selected case [final BoxedObject b, ...final ink]
                    when (b is TextBlock || b is StickyNote) &&
                        ink.every((o) => o is Stroke)) {
                  _startEdit(b);
                }
              }
            }
          } else if (e is PointerMoveEvent) {
            _ink.extendLasso(e.localPosition);
          } else if (ended) {
            _ink.endLasso(_toPage);
          }
        case InkTool.pen ||
            InkTool.marker ||
            InkTool.highlighter ||
            InkTool.pencil ||
            InkTool.crayon:
          if (e is PointerMoveEvent) {
            _ink.extend(_inkPoint(e.localPosition), pressure, e.timeStamp);
            if ((e.localPosition - _holdAt).distance > _holdSlop) {
              _hold(e.localPosition);
            }
          } else if (ended) {
            _holdTimer?.cancel();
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

  /// Handle being dragged, and the page point the drag started at.
  ({FrameHandle handle, Offset from})? _frameDrag;

  /// Screen pixels around a handle that still grab it.
  static const double _handleReach = 14;

  /// Where the lasso tool's press landed, and whether it was on an
  /// existing selection (a tap there edits text).
  Offset _downAt = Offset.zero;
  bool _tapOnSelection = false;

  // Inserting objects.

  /// Colour for new text and shapes: the current tool's, or the pen's.
  int get _insertColor =>
      (_settings.tool.draws ? _settings.color : _settings.colorOf(InkTool.pen))
          .toARGB32();

  /// Page point at the middle of the window.
  Offset get _viewCentre =>
      _toPage(Offset(_viewport.width / 2, _viewport.height / 2));

  /// A box of page size [w] x [h] centred on page point [c].
  static Box _boxAt(Offset c, double w, double h) =>
      Box(x: c.dx - w / 2, y: c.dy - h / 2, width: w, height: h);

  /// Switches to the select tool, which owns moving and resizing.
  void _useSelectTool() {
    if (_settings.tool != InkTool.lasso) {
      _onSettings(_settings.withTool(InkTool.lasso));
    }
  }

  void _insertSticky() {
    _useSelectTool();
    _startEdit(
      StickyNote(
        box: _boxAt(_viewCentre, 220, 220),
        color: AppColors.stickyNotes.first.toARGB32(),
      ),
    );
  }

  void _insertText() {
    _useSelectTool();
    _startEdit(
      fitText(
        TextBlock(
          box: _boxAt(_viewCentre, 320, 30),
          text: '',
          color: _insertColor,
          fontSize: 20,
        ),
      ),
    );
  }

  void _insertShape(ShapeKind kind) {
    _useSelectTool();
    final line = kind == ShapeKind.line || kind == ShapeKind.arrow;
    _ink.insert(
      ShapeObj(
        box: _boxAt(_viewCentre, line ? 200 : 160, line ? 0 : 120),
        kind: kind,
        strokeColor: _insertColor,
        strokeWidth: 3,
      ),
    );
  }

  void _tell(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Longest side of a newly placed picture, in page units.
  static const double _imageSide = 480;

  /// Decodes [bytes], stores them and places the picture centred on
  /// screen point [at] (the window's middle when null).
  Future<void> _insertImage(Uint8List bytes, {Offset? at}) async {
    final save = widget.onSaveImage;
    if (save == null) return;
    final String id;
    final double w;
    final double h;
    try {
      final image = await CanvasImages.decodeImage(bytes);
      var stored = bytes;
      // Clipboard pictures arrive as BMP; keep them as PNG instead.
      if (LibraryRepository.imageExtension(bytes) == null) {
        final png = await image.toByteData(format: ImageByteFormat.png);
        stored = png!.buffer.asUint8List();
      }
      id = save(stored);
      CanvasImages.put(id, image);
      w = image.width.toDouble();
      h = image.height.toDouble();
    } on Exception {
      _tell('That picture could not be read.');
      return;
    }
    if (!mounted) return;
    final k = math.min(1, _imageSide / math.max(w, h));
    _useSelectTool();
    _ink.insert(
      ImageObj(
        box: _boxAt(at == null ? _viewCentre : _toPage(at), w * k, h * k),
        imageId: id,
      ),
    );
  }

  static const _imageTypes = XTypeGroup(
    label: 'Pictures',
    extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'],
  );

  Future<void> _pickImage() async {
    final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
    if (file != null) await _insertImage(await file.readAsBytes());
  }

  /// Ctrl+V: a copied picture, or a copied picture file.
  Future<void> _paste() async {
    if (widget.onSaveImage == null) return;
    final image = await Pasteboard.image;
    if (image != null) return _insertImage(image);
    for (final path in await Pasteboard.files()) {
      if (_isImagePath(path)) {
        return _insertImage(await File(path).readAsBytes());
      }
    }
  }

  static bool _isImagePath(String path) {
    final dot = path.lastIndexOf('.');
    return dot >= 0 &&
        _imageTypes.extensions!.contains(path.substring(dot + 1).toLowerCase());
  }

  Future<void> _onDrop(DropDoneDetails d) async {
    var at = d.localPosition;
    for (final f in d.files) {
      if (!_isImagePath(f.path)) continue;
      await _insertImage(await f.readAsBytes(), at: at);
      at += const Offset(24, 24);
    }
  }

  // Handwriting to text.

  /// Recognises the selected handwriting and replaces it with a text
  /// block in the same place and colour, sized like the writing.
  Future<void> _convertToText() async {
    final selection = _ink.selected;
    final strokes = selection.whereType<Stroke>().toList();
    if (strokes.isEmpty) return;
    final String text;
    try {
      text = (await Handwriting.recognize(strokes)).trim();
    } on PlatformException catch (e) {
      _tell('Handwriting could not be read: ${e.message}');
      return;
    } on MissingPluginException {
      _tell('Handwriting recognition is not available here.');
      return;
    }
    // The user moved on while it was recognising.
    if (!mounted || !identical(_ink.selected, selection)) return;
    if (text.isEmpty) {
      _tell(
        'No handwriting recognised. Is a Windows handwriting language '
        'installed?',
      );
      return;
    }
    var b = strokes.first.bounds;
    for (final s in strokes.skip(1)) {
      b = b.union(s.bounds);
    }
    final lines = text.split('\n').length;
    final fontSize = (b.height / lines * 0.6).clamp(8.0, 200.0);
    _ink.replaceWith(
      strokes,
      fitText(
        TextBlock(
          box: Box(
            x: b.left,
            y: b.top,
            width: math.max(b.width, fontSize * 4),
            height: b.height,
          ),
          text: text,
          color: strokes.first.color,
          fontSize: fontSize,
        ),
      ),
    );
  }

  // Text editing.

  final _editText = TextEditingController();
  final _editFocus = FocusNode();
  final _canvasFocus = FocusNode();

  void _startEdit(BoxedObject o) {
    _ink.beginEdit(o);
    _editText.text = switch (o) {
      TextBlock(:final text) || StickyNote(:final text) => text,
      _ => '',
    };
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editFocus.requestFocus();
    });
  }

  /// Shortcuts (Ctrl+Z, Delete, ...) only reach the canvas while focus is
  /// inside it. Focus can end up elsewhere (a closed popup, a removed
  /// widget, the window), so any press, scroll or pinch on the page takes
  /// it back, unless a text box on the page is being edited.
  void _takeFocus() {
    if (_ink.editing == null && !_canvasFocus.hasFocus) {
      _canvasFocus.requestFocus();
    }
  }

  /// Ends text editing, if any. Empty text blocks are removed.
  void _endEdit() {
    final o = _ink.editing;
    if (o == null) return;
    final text = _editText.text;
    final BoxedObject? result = switch (o) {
      TextBlock() when text.trim().isEmpty => null,
      TextBlock() when text == o.text => o,
      TextBlock() => fitText(o.copyWith(text: text)),
      StickyNote() when text == o.text => o,
      StickyNote() => o.copyWith(text: text),
      _ => o,
    };
    _ink.endEdit(result);
    if (result != null) _ink.select([result]);
    setState(() {});
    _canvasFocus.requestFocus();
  }

  /// The text field over the object being edited, following the camera.
  Widget _editOverlay() {
    final o = _ink.editing;
    if (o == null) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    final box = o.box;
    final field = TextField(
      controller: _editText,
      focusNode: _editFocus,
      maxLines: null,
      style: o is TextBlock ? textStyle(o, dark: _ink.dark) : stickyStyle(),
      decoration: const InputDecoration.collapsed(hintText: 'Type here'),
    );
    return Positioned.fill(
      child: ListenableBuilder(
        listenable: _camera,
        builder: (context, _) {
          final cam = _cam;
          return Transform(
            transform: Matrix4.identity()
              ..translateByDouble(cam.x, cam.y, 0, 1)
              ..scaleByDouble(cam.scale, cam.scale, 1, 1)
              ..translateByDouble(box.centreX, box.centreY, 0, 1)
              ..rotateZ(box.rotation)
              ..translateByDouble(-box.width / 2, -box.height / 2, 0, 1),
            child: Align(
              alignment: Alignment.topLeft,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): _endEdit,
                },
                child: switch (o) {
                  StickyNote(:final color) => Container(
                    width: box.width,
                    height: box.height,
                    padding: const EdgeInsets.all(kStickyPadding),
                    decoration: BoxDecoration(
                      color: Color(color),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: const [
                        BoxShadow(blurRadius: 8, color: Color(0x33000000)),
                      ],
                    ),
                    child: field,
                  ),
                  _ => SizedBox(width: box.width, child: field),
                },
              ),
            ),
          );
        },
      ),
    );
  }

  void _onTouch(PointerEvent e) {
    if (e is PointerDownEvent) {
      // Palm rejection: touch never draws, and is ignored near the pen.
      if (_pen.isNear(e.timeStamp) || _inkPointer != null) return;
      if (_touches.isEmpty && _onRulerPointer(e)) return;
      _touches[e.pointer] = e.localPosition;
      return;
    }
    if (_onRulerPointer(e)) return;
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

  void _onPanZoomStart(PointerPanZoomStartEvent e) {
    _takeFocus();
    _trackpadScale = 1;
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    _pan(e.localPanDelta);
    final factor = e.scale / _trackpadScale;
    _trackpadScale = e.scale;
    // The cursor stays put during a trackpad pinch, so zoom about it.
    if (factor != 1) _zoom(e.localPosition, factor);
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    _takeFocus();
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
    // Clear of the frame and its handles, so it never covers one.
    final frame = selectionFrame(_ink.selected);
    final points = [
      ...frameCorners(frame, _cam),
      for (final h in FrameHandle.values) handlePosition(h, frame, _cam),
    ];
    final ys = points.map((p) => p.dy);
    final centreX = points.take(4).fold(0.0, (x, p) => x + p.dx) / 4;
    // Above the selection, or below it if it would leave the window.
    final above = ys.reduce(math.min) - 52;
    final top = above >= 8 ? above : ys.reduce(math.max) + 16;
    // A wide slot centred on the selection; the pill sizes itself inside.
    return Positioned(
      left: centreX - 180,
      top: top,
      width: 360,
      child: Center(
        child: Material(
          color: AppColors.ink,
          shape: const StadiumBorder(),
          elevation: 3,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_ink.selected case [final StickyNote note, ...final ink]
                  when ink.every((o) => o is Stroke))
                for (final c in AppColors.stickyNotes)
                  Semantics(
                    button: true,
                    label: 'Note colour',
                    child: GestureDetector(
                      onTap: () => _ink.replaceSelection([
                        note.copyWith(color: c.toARGB32()),
                        ...ink,
                      ]),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: CircleAvatar(radius: 9, backgroundColor: c),
                      ),
                    ),
                  ),
              if (_ink.selected.any((o) => o is Stroke))
                InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => unawaited(_convertToText()),
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(14, 8, 4, 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.text_fields,
                          size: 18,
                          color: AppColors.chrome,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'To text',
                          style: TextStyle(
                            color: AppColors.chrome,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              InkWell(
                customBorder: const StadiumBorder(),
                onTap: _ink.deleteSelection,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: AppColors.chrome,
                      ),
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
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark != _ink.dark) {
      // After the frame: the setter notifies listeners.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ink.dark = dark;
      });
    }
    if (viewport != _viewport || pixelRatio != _pixelRatio) {
      _viewport = viewport;
      _pixelRatio = pixelRatio;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncView();
      });
    }

    return CallbackShortcuts(
      // Off while typing: these sit nearer the text field than Flutter's
      // text editing keys, so Backspace, Ctrl+Z and Ctrl+V would never
      // reach it.
      bindings: _ink.editing != null
          ? const {}
          : {
              const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                  _ink.undo,
              const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                  _ink.redo,
              const SingleActivator(
                LogicalKeyboardKey.keyZ,
                control: true,
                shift: true,
              ): _ink.redo,
              const SingleActivator(LogicalKeyboardKey.delete):
                  _ink.deleteSelection,
              const SingleActivator(LogicalKeyboardKey.backspace):
                  _ink.deleteSelection,
              const SingleActivator(LogicalKeyboardKey.escape):
                  _ink.clearSelection,
              const SingleActivator(
                LogicalKeyboardKey.keyV,
                control: true,
              ): () =>
                  unawaited(_paste()),
              for (final t in InkTool.values)
                CharacterActivator(t.shortcut): () =>
                    _onSettings(_settings.withTool(t)),
            },
      child: Focus(
        focusNode: _canvasFocus,
        autofocus: true,
        child: Scaffold(
          body: DropTarget(
            enable: widget.onSaveImage != null,
            onDragDone: (d) => unawaited(_onDrop(d)),
            child: Stack(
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
                        if (_grid.value != 'none' || _sheets.value != 'off')
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: _GridPainter(
                                _camera,
                                _grid.value,
                                _sheets.value,
                                AppChrome.of(context).text
                                    .withValues(alpha: 0.18),
                              ),
                            ),
                          ),
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: _CommittedPainter(_ink, _camera),
                          ),
                        ),
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: _LivePainter(
                              _ink,
                              _camera,
                              _pixelRatio,
                              predict: _settings.prediction,
                            ),
                          ),
                        ),
                        RepaintBoundary(
                          child: CustomPaint(painter: _RulerPainter(_ruler)),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: _paletteLeft ? 20 : null,
                  right: _paletteLeft ? null : 20,
                  // Below the top bar, so the two never overlap; the palette
                  // scales down to fit short windows.
                  top: 72,
                  bottom: 16,
                  child: Center(
                    child: Transform.translate(
                      offset: _paletteDrag,
                      child: ToolPalette(
                        settings: _settings,
                        onChanged: _onSettings,
                        history: _ink.history,
                        onUndo: _ink.undo,
                        onRedo: _ink.redo,
                        onPickColor: () =>
                            setState(() => _pickerOpen = !_pickerOpen),
                        onDragUpdate: _onPaletteDrag,
                        onDragEnd: _onPaletteDragEnd,
                        dockedLeft: _paletteLeft,
                        pickerOpen: _pickerOpen,
                      ),
                    ),
                  ),
                ),
                if (_pickerOpen)
                  Positioned(
                    left: _paletteLeft ? 110 : null,
                    right: _paletteLeft ? null : 110,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: ColorPickerPanel(
                        color: _settings.color,
                        onChanged: (c) => _onSettings(_settings.withColor(c)),
                        onClose: _closePicker,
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
                    rulerShown: _ruler.value != null,
                    onToggleRuler: _toggleRuler,
                    grid: _grid.value,
                    sheets: _sheets.value,
                    onGrid: (g) => setState(() {
                      if (sheetStyles.any((s) => s.$1 == g)) {
                        _sheets.value = g;
                      } else {
                        _grid.value = g;
                      }
                    }),
                    insertItems: [
                      (
                        'Sticky note',
                        Icons.sticky_note_2_outlined,
                        _insertSticky,
                      ),
                      ('Text', Icons.title, _insertText),
                      (
                        'Rectangle',
                        Icons.crop_square,
                        () => _insertShape(ShapeKind.rectangle),
                      ),
                      (
                        'Ellipse',
                        Icons.circle_outlined,
                        () => _insertShape(ShapeKind.ellipse),
                      ),
                      (
                        'Line',
                        Icons.horizontal_rule,
                        () => _insertShape(ShapeKind.line),
                      ),
                      (
                        'Arrow',
                        Icons.arrow_right_alt,
                        () => _insertShape(ShapeKind.arrow),
                      ),
                      if (widget.onSaveImage != null)
                        ('Picture…', Icons.image_outlined, _pickImage),
                    ],
                  ),
                ),
                if (widget.header != null)
                  Positioned(left: 16, top: 16, child: widget.header!),
                Positioned(
                  left: 16,
                  bottom: 16,
                  child: Row(
                    children: [
                      ZoomIndicator(
                        camera: _camera,
                        onReset: _resetZoom,
                        onZoomIn: () => _zoomStep(1.25),
                        onZoomOut: () => _zoomStep(0.8),
                        onShowAll: _showAll,
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: AppChrome.of(context).surface,
                        shape: CircleBorder(
                          side: BorderSide(color: AppChrome.of(context).border),
                        ),
                        elevation: 2,
                        shadowColor: const Color(0x33000000),
                        child: IconButton(
                          tooltip: 'Keyboard shortcuts',
                          icon: const Icon(Icons.question_mark, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => unawaited(showShortcuts(context)),
                        ),
                      ),
                    ],
                  ),
                ),
                ListenableBuilder(
                  listenable: Listenable.merge([_ink.selectionBounds, _camera]),
                  builder: (context, _) => _selectionActions(),
                ),
                _editOverlay(),
              ],
            ),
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
    required this.rulerShown,
    required this.onToggleRuler,
    required this.grid,
    required this.sheets,
    required this.onGrid,
    required this.insertItems,
  });

  final InkBuffer ink;
  final ToolSettings settings;
  final ValueChanged<ToolSettings> onSettings;
  final bool rulerShown;
  final VoidCallback onToggleRuler;
  final String grid;
  final String sheets;

  /// A grid style or a sheet style from the grid menu.
  final ValueChanged<String> onGrid;

  /// Insert menu entries: label, icon, action.
  final List<(String, IconData, VoidCallback)> insertItems;

  @override
  Widget build(BuildContext context) {
    // Same pill as the page header, so the tools read as one group.
    return Material(
      color: AppChrome.of(context).surface,
      elevation: 2,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: _tools(context),
      ),
    );
  }

  Widget _tools(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<VoidCallback>(
          tooltip: 'Insert',
          icon: const Icon(Icons.add_box_outlined),
          onSelected: (action) => action(),
          itemBuilder: (context) => [
            for (final (label, icon, action) in insertItems)
              PopupMenuItem(
                value: action,
                child: ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
          ],
        ),
        IconButton(
          tooltip: rulerShown ? 'Hide ruler' : 'Ruler',
          isSelected: rulerShown,
          icon: const Icon(Icons.straighten),
          onPressed: onToggleRuler,
        ),
        PopupMenuButton<String>(
          tooltip: 'Grid',
          icon: Icon(
            Icons.grid_4x4,
            color: grid == 'none'
                ? null
                : Theme.of(context).colorScheme.primary,
          ),
          initialValue: grid,
          onSelected: onGrid,
          itemBuilder: (context) => [
            for (final (value, label) in gridStyles)
              CheckedPopupMenuItem(
                value: value,
                checked: value == grid,
                child: Text(label),
              ),
            const PopupMenuDivider(),
            for (final (value, label) in sheetStyles)
              CheckedPopupMenuItem(
                value: value,
                checked: value == sheets,
                child: Text(label),
              ),
          ],
        ),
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
            const PopupMenuDivider(),
            CheckedPopupMenuItem(
              value: settings.withPrediction(!settings.prediction),
              checked: settings.prediction,
              child: const Text('Predict pen tip'),
            ),
          ],
        ),
        const SizedBox(height: 24, child: VerticalDivider(width: 16)),
        IconButton(
          tooltip: 'Clear page',
          icon: const Icon(Icons.delete_sweep_outlined),
          onPressed: () => _confirmClear(context),
        ),
      ],
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Clear this page?'),
        content: const Text(
          'Removes everything on the page. Ctrl+Z brings it back until you '
          'leave the page.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok ?? false) ink.clear();
  }
}

/// Page-to-device mapping for the full-window canvas layers, with page
/// content shifted by [offset] page units (a selection being dragged).
PageMap _screenMap(Camera cam, double dpr, Offset offset) => (
  scale: dpr * cam.scale,
  dx: dpr * (cam.x + cam.scale * offset.dx),
  dy: dpr * (cam.y + cam.scale * offset.dy),
);

void _applyCamera(Canvas canvas, Camera cam) {
  canvas
    ..translate(cam.x, cam.y)
    ..scale(cam.scale);
}

/// Grid choices for the top bar and settings: stored value, label.
/// A4 sheet guide choices, as in the grid menu.
const sheetStyles = [
  ('portrait', 'A4 sheets: portrait'),
  ('landscape', 'A4 sheets: landscape'),
  ('off', 'A4 sheets: off'),
];

const gridStyles = [
  ('none', 'None'),
  ('dots', 'Dots'),
  ('squares', 'Squares'),
  ('lines', 'Lines'),
];

/// Dots, squares or ruled lines every 32 page units, spaced out in powers
/// of two when zoomed out so there are never more than a few thousand.
class _GridPainter extends CustomPainter {
  _GridPainter(this.camera, this.style, this.sheets, this.color)
    : super(repaint: camera);

  final ValueNotifier<Camera> camera;
  final String style;
  final String sheets;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (sheets != 'off') _paintSheets(canvas, size);
    if (style != 'none') _paintGrid(canvas, size);
  }

  /// A4 sheet borders on the fixed grid `pagePdf` prints.
  void _paintSheets(Canvas canvas, Size size) {
    final cam = camera.value;
    final tw = (sheets == 'landscape' ? a4Long : a4Short) * cam.scale;
    final th = (sheets == 'landscape' ? a4Short : a4Long) * cam.scale;
    final paint = Paint()
      ..color = color.withValues(alpha: math.min(1, color.a * 3))
      ..strokeWidth = 1.5;
    for (var x = cam.x % tw; x < size.width; x += tw) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = cam.y % th; y < size.height; y += th) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    final cam = camera.value;
    var step = 32 * cam.scale;
    while (step < 16) {
      step *= 2;
    }
    final x0 = cam.x % step;
    final y0 = cam.y % step;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round;
    if (style == 'dots') {
      canvas.drawPoints(PointMode.points, [
        for (var y = y0; y < size.height; y += step)
          for (var x = x0; x < size.width; x += step) Offset(x, y),
      ], paint..strokeWidth = 2);
      return;
    }
    // Lines are fainter than dots: a dot covers far less paper.
    paint
      ..strokeWidth = 1
      ..color = color.withValues(alpha: color.a * 0.6);
    for (var y = y0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    if (style == 'squares') {
      for (var x = x0; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.camera != camera ||
      old.style != style ||
      old.sheets != sheets ||
      old.color != color;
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
  _LivePainter(this.ink, this.camera, this.dpr, {required this.predict})
    : super(repaint: Listenable.merge([ink.live, camera]));

  final InkBuffer ink;
  final ValueNotifier<Camera> camera;

  /// Device pixels per logical pixel, for brush shader grain.
  final double dpr;

  final bool predict;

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
    if (selected.isNotEmpty) _paintSelection(canvas, cam, dpr, live);

    final s = live.stroke;
    if (s != null) {
      canvas.save();
      _applyCamera(canvas, cam);
      paintStroke(
        canvas,
        s,
        _screenMap(cam, dpr, Offset.zero),
        dark: ink.dark,
        tip: s.isSealed || !predict
            ? null
            : s.predictTip(_lookAhead, _maxPredictPx),
      );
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
          Paint()..color = Color(ink.dark ? 0x14FFFFFF : 0x14000000),
        )
        ..drawCircle(
          c,
          live.cursorRadius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = Color(ink.dark ? 0x66FFFFFF : 0x66000000),
        );
    }
  }

  /// Selected objects (offset while dragging, or their preview while
  /// resizing or rotating), a dashed frame round them and its handles.
  void _paintSelection(Canvas canvas, Camera cam, double dpr, LiveInk live) {
    final offset = live.selectionOffset;
    final shown = live.preview ?? live.selected;
    canvas.save();
    _applyCamera(canvas, cam);
    canvas.translate(offset.dx, offset.dy);
    final map = _screenMap(cam, dpr, offset);
    for (final o in shown) {
      paintObject(canvas, o, map, dark: ink.dark);
    }
    canvas.restore();

    final frame = selectionFrame(shown).translate(offset.dx, offset.dy);
    final corners = frameCorners(frame, cam);
    _dashed(canvas, corners, _selectionLine);
    for (final h in FrameHandle.values) {
      final at = handlePosition(h, frame, cam);
      canvas
        ..drawCircle(at, 6, Paint()..color = AppColors.chrome)
        ..drawCircle(at, 6, _selectionLine);
    }
  }

  /// A dashed closed outline through [points].
  static void _dashed(Canvas canvas, List<Offset> points, Paint paint) {
    const dash = 6.0;
    const gap = 4.0;
    void line(Offset a, Offset b) {
      final length = (b - a).distance;
      if (length == 0) return;
      final dir = (b - a) / length;
      for (var d = 0.0; d < length; d += dash + gap) {
        canvas.drawLine(
          a + dir * d,
          a + dir * math.min(d + dash, length),
          paint,
        );
      }
    }

    for (var i = 0; i < points.length; i++) {
      line(points[i], points[(i + 1) % points.length]);
    }
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.ink != ink ||
      old.camera != camera ||
      old.dpr != dpr ||
      old.predict != predict;
}

/// The ruler: a translucent bar with ticks along both edges and its angle
/// in the middle.
class _RulerPainter extends CustomPainter {
  _RulerPainter(this.ruler) : super(repaint: ruler);

  final ValueNotifier<Ruler?> ruler;

  static final _body = Paint()..color = const Color(0xD9EDEDEA);
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = const Color(0x66000000);

  @override
  void paint(Canvas canvas, Size size) {
    final r = ruler.value;
    if (r == null) return;
    const half = Ruler.length / 2;
    const edge = Ruler.width / 2;
    final ticks = Path();
    for (var d = -half; d <= half; d += 10) {
      final long = d % 50 == 0 ? 12.0 : 6.0;
      ticks
        ..moveTo(d, -edge)
        ..lineTo(d, -edge + long)
        ..moveTo(d, edge)
        ..lineTo(d, edge - long);
    }
    final label = TextPainter(
      text: TextSpan(
        text: '${r.degrees}°',
        style: const TextStyle(
          color: AppColors.ink,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas
      ..save()
      ..translate(r.x, r.y)
      ..rotate(r.angle)
      ..drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: Ruler.length,
          height: Ruler.width,
        ),
        _body,
      )
      ..drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: Ruler.length,
          height: Ruler.width,
        ),
        _line,
      )
      ..drawPath(ticks, _line);
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    label.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.ruler != ruler;
}
