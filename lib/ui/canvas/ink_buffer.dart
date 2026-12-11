import 'dart:collection';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/commands/command.dart';
import 'package:waltzjotter/domain/commands/command_stack.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/ui/canvas/ink_raster.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';
import 'package:waltzjotter/ui/canvas/live_ink.dart';

/// The page's ink in page coordinates, its undo history, and the cached
/// renderings the painters draw.
///
/// - [live] repaints alone while writing.
/// - Committed strokes are recorded into one vector picture, and that
///   picture is rasterised into [raster] for the current view. Painters draw
///   the raster, so frame cost does not grow with the page.
///
/// Replaced by the domain page model and repositories in steps 3 and 5.
class InkBuffer extends ChangeNotifier {
  final live = LiveInk();
  final _history = CommandStack();
  final List<InkStroke> _strokes = [];

  /// Undo and redo availability, for buttons.
  final history = ValueNotifier<({bool undo, bool redo})>((
    undo: false,
    redo: false,
  ));

  ui.Picture? _vector;
  InkRaster? _raster;

  Camera _camera = const Camera();
  Size _viewport = Size.zero;
  double _pixelRatio = 1;

  /// Strokes removed by the erase gesture in progress, in removal order.
  List<(int, InkStroke)>? _erased;

  UnmodifiableListView<InkStroke> get strokes => UnmodifiableListView(_strokes);

  /// Committed ink as a raster for the current view, or null if empty.
  InkRaster? get raster => _raster;

  /// Committed ink as vectors, for before the first raster exists.
  ui.Picture? get vector => _vector;

  // View.

  /// Call on every camera or window change. Retakes the raster only when
  /// the old one no longer covers the view.
  void setView(Camera camera, Size viewport, double pixelRatio) {
    _camera = camera;
    _viewport = viewport;
    _pixelRatio = pixelRatio;
    final r = _raster;
    if (_vector != null &&
        (r == null || !r.covers(camera, viewport, pixelRatio))) {
      // Same window means the camera is moving: retake cheaply, settle()
      // makes it crisp. A new or resized window gets full resolution.
      final moving =
          r != null &&
          r.viewport == viewport &&
          r.devicePixelRatio == pixelRatio;
      _retakeRaster(resolution: moving ? _motionResolution : 1);
      notifyListeners();
    }
  }

  /// Raster resolution for retakes while the camera moves.
  static const double _motionResolution = 0.5;

  /// Call once the camera has stopped moving: retakes a crisp raster.
  void settle() {
    final r = _raster;
    if (r != null && (r.camera != _camera || !r.isFull)) {
      _retakeRaster();
      notifyListeners();
    }
  }

  /// Replaces the page's strokes (sealed) and clears history.
  void load(List<InkStroke> strokes) {
    _strokes
      ..clear()
      ..addAll(strokes);
    _history.clear();
    _historyChanged();
    _strokesChanged();
  }

  // Drawing.

  void begin(InkStroke s, Offset p, double pressure, Duration t) {
    commit();
    s.add(p, pressure, t);
    live
      ..stroke = s
      ..changed();
  }

  void extend(Offset p, double pressure, Duration t) {
    final s = live.stroke;
    if (s == null) return;
    s.add(p, pressure, t);
    live.changed();
  }

  /// Finishes the live stroke and records it for undo.
  void commit() {
    final s = live.stroke;
    if (s == null) return;
    live
      ..stroke = null
      ..changed();
    s.seal();
    _history.record(_AddStroke(this, s));
    _addStroke(s);
    _historyChanged();
  }

  // Erasing.

  void beginErase() => _erased = [];

  /// Stroke eraser: removes whole strokes touched by the eraser circle.
  void eraseAt(Offset p, double radius) {
    final erased = _erased;
    if (erased == null) return;
    var removed = false;
    // From the end, so earlier indices stay valid; undo reinserts in
    // reverse removal order to restore the exact stacking.
    for (var i = _strokes.length - 1; i >= 0; i--) {
      if (_strokes[i].hit(p, radius)) {
        erased.add((i, _strokes.removeAt(i)));
        removed = true;
      }
    }
    if (removed) _strokesChanged();
  }

  void endErase() {
    final erased = _erased;
    _erased = null;
    if (erased == null || erased.isEmpty) return;
    _history.record(_RemoveStrokes(this, erased));
    _historyChanged();
  }

  void setCursor(Offset? p, double radius) {
    if (live.cursor == p && live.cursorRadius == radius) return;
    live
      ..cursor = p
      ..cursorRadius = radius
      ..changed();
  }

  /// Removes every stroke, undoably.
  void clear() {
    commit();
    if (_strokes.isEmpty) return;
    _history.execute(
      _RemoveStrokes(this, [
        for (var i = _strokes.length - 1; i >= 0; i--) (i, _strokes[i]),
      ]),
    );
    _historyChanged();
  }

  // History.

  bool get _busy => live.stroke != null || _erased != null;

  void undo() {
    if (_busy || !_history.undo()) return;
    _historyChanged();
  }

  void redo() {
    if (_busy || !_history.redo()) return;
    _historyChanged();
  }

  void _historyChanged() =>
      history.value = (undo: _history.canUndo, redo: _history.canRedo);

  // Rendering caches.

  /// Appends one stroke: paints it onto the existing raster instead of
  /// redrawing the page.
  void _addStroke(InkStroke s) {
    _strokes.add(s);
    _rebuildVector();
    final old = _raster;
    if (old != null) {
      _raster = old.withStroke(s);
      old.dispose();
    } else {
      _retakeRaster();
    }
    notifyListeners();
  }

  /// Any other change: rebuild the vector picture and the raster.
  void _strokesChanged() {
    _rebuildVector();
    _retakeRaster();
    notifyListeners();
  }

  void _rebuildVector() {
    _vector?.dispose();
    if (_strokes.isEmpty) {
      _vector = null;
      return;
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in _strokes) {
      s.paint(canvas);
    }
    _vector = recorder.endRecording();
  }

  void _retakeRaster({double resolution = 1}) {
    _raster?.dispose();
    final v = _vector;
    _raster = v == null || _viewport.isEmpty
        ? null
        : InkRaster.take(
            v,
            _camera,
            _viewport,
            _pixelRatio,
            resolution: resolution,
          );
  }

  @override
  void dispose() {
    _vector?.dispose();
    _raster?.dispose();
    live.dispose();
    history.dispose();
    super.dispose();
  }
}

class _AddStroke implements Command {
  _AddStroke(this.ink, this.stroke);

  final InkBuffer ink;
  final InkStroke stroke;

  @override
  void apply() => ink._addStroke(stroke);

  @override
  void revert() {
    ink._strokes.remove(stroke);
    ink._strokesChanged();
  }
}

class _RemoveStrokes implements Command {
  _RemoveStrokes(this.ink, this.removed);

  final InkBuffer ink;

  /// (index at removal time, stroke), in removal order.
  final List<(int, InkStroke)> removed;

  @override
  void apply() {
    for (final (i, _) in removed) {
      ink._strokes.removeAt(i);
    }
    ink._strokesChanged();
  }

  @override
  void revert() {
    for (final (i, s) in removed.reversed) {
      ink._strokes.insert(i, s);
    }
    ink._strokesChanged();
  }
}
