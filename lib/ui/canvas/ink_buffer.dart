import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/commands/command.dart';
import 'package:waltzjotter/domain/commands/command_stack.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/geometry/erase_circle.dart';
import 'package:waltzjotter/domain/geometry/lasso.dart';
import 'package:waltzjotter/ui/canvas/ink_raster.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';
import 'package:waltzjotter/ui/canvas/live_ink.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// The page's ink in page coordinates, its undo history, and the cached
/// raster the painters draw.
///
/// - [live] repaints alone while writing.
/// - Committed strokes are rasterised into [raster] for the current view
///   (culled to it). Painters draw the raster, so frame cost does not grow
///   with the page. A new stroke is painted onto the raster; anything else
///   schedules one retake for the next frame.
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

  InkRaster? _raster;
  bool _retakeScheduled = false;

  Camera _camera = const Camera();
  Size _viewport = Size.zero;
  double _pixelRatio = 1;

  /// Edits made by the erase gesture in progress, in order.
  List<_Op>? _erasing;
  EraserMode _eraserMode = EraserMode.stroke;

  UnmodifiableListView<InkStroke> get strokes => UnmodifiableListView(_strokes);

  /// Committed ink as a raster for the current view, or null if empty.
  InkRaster? get raster => _raster;

  // View.

  /// Call on every camera or window change. Retakes the raster only when
  /// the old one no longer covers the view.
  void setView(Camera camera, Size viewport, double pixelRatio) {
    _camera = camera;
    _viewport = viewport;
    _pixelRatio = pixelRatio;
    final r = _raster;
    if (_strokes.isNotEmpty &&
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
    _setSelection(const [], retake: false);
    _strokes
      ..clear()
      ..addAll(strokes);
    _history.clear();
    _historyChanged();
    _strokesChanged();
  }

  // Selection.

  /// Selection bounds in page coordinates while idle; null when nothing is
  /// selected or while dragging. Drives the floating selection actions.
  final selectionBounds = ValueNotifier<Rect?>(null);

  Set<InkStroke> _selectedSet = {};
  bool _moving = false;

  /// A stroke is selected when at least this share of it is inside the loop.
  static const double _lassoShare = 0.5;

  bool get hasSelection => live.selected.isNotEmpty;

  void beginLasso(Offset screen) {
    commit();
    clearSelection();
    live
      ..lasso = [screen]
      ..changed();
  }

  void extendLasso(Offset screen) {
    final loop = live.lasso;
    if (loop == null) return;
    loop.add(screen);
    live.changed();
  }

  /// Closes the lasso and selects the strokes inside it. [toPage] converts
  /// the loop from screen to page coordinates.
  void endLasso(Offset Function(Offset screen) toPage) {
    final loop = live.lasso;
    live.lasso = null;
    if (loop == null || loop.length < 3) {
      live.changed();
      return;
    }
    final poly = <double>[];
    var area = Rect.zero;
    for (var i = 0; i < loop.length; i++) {
      final p = toPage(loop[i]);
      poly
        ..add(p.dx)
        ..add(p.dy);
      area = i == 0
          ? Rect.fromLTWH(p.dx, p.dy, 0, 0)
          : area.expandToInclude(Rect.fromLTWH(p.dx, p.dy, 0, 0));
    }
    _setSelection([
      for (final s in _strokes)
        if (s.bounds.overlaps(area.inflate(1)) &&
            fractionInside(s.samples, s.length, InkStroke.stride, poly) >=
                _lassoShare)
          s,
    ]);
  }

  void clearSelection() {
    if (live.selected.isEmpty) return;
    _setSelection(const []);
  }

  /// Whether page point [p] is on the selection (its bounds, padded by
  /// [slop] page units), so a drag there moves it.
  bool selectionContains(Offset p, double slop) {
    final b = _selectionRect();
    return b != null && b.inflate(slop).contains(p);
  }

  void beginMove() {
    if (live.selected.isEmpty) return;
    _moving = true;
    selectionBounds.value = null;
  }

  void moveSelection(Offset offset) {
    if (!_moving) return;
    live
      ..selectionOffset = offset
      ..changed();
  }

  void endMove() {
    if (!_moving) return;
    _moving = false;
    final offset = live.selectionOffset;
    live.selectionOffset = Offset.zero;
    if (offset != Offset.zero) {
      _history.execute(_Move(this, List.of(live.selected), offset));
      _historyChanged();
    }
    selectionBounds.value = _selectionRect();
    live.changed();
  }

  /// Removes the selected strokes, undoably.
  void deleteSelection() {
    if (live.selected.isEmpty || _moving) return;
    final selected = _selectedSet;
    final ops = [
      for (var i = _strokes.length - 1; i >= 0; i--)
        if (selected.contains(_strokes[i])) _Op.remove(i, _strokes[i]),
    ];
    _setSelection(const [], retake: false);
    _history.execute(_Edit(this, ops));
    _historyChanged();
  }

  void _setSelection(List<InkStroke> strokes, {bool retake = true}) {
    live
      ..selected = strokes
      ..selectionOffset = Offset.zero
      ..changed();
    _selectedSet = strokes.toSet();
    selectionBounds.value = _selectionRect();
    // Selected strokes leave the raster and draw on the live layer.
    if (retake) _strokesChanged();
  }

  Rect? _selectionRect() {
    final selected = live.selected;
    if (selected.isEmpty) return null;
    var r = selected.first.inkBounds;
    for (final s in selected.skip(1)) {
      r = r.expandToInclude(s.inkBounds);
    }
    return r;
  }

  // Drawing.

  void begin(InkStroke s, Offset p, double pressure, Duration t) {
    commit();
    clearSelection();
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

  void beginErase(EraserMode mode) {
    clearSelection();
    _erasing = [];
    _eraserMode = mode;
  }

  /// Removes ink under the eraser circle: whole strokes in
  /// [EraserMode.stroke], only the covered part in [EraserMode.partial].
  void eraseAt(Offset p, double radius) {
    final ops = _erasing;
    if (ops == null) return;
    var changed = false;
    // From the end, so earlier indices stay valid while editing.
    for (var i = _strokes.length - 1; i >= 0; i--) {
      final s = _strokes[i];
      if (!s.hit(p, radius)) continue;
      List<Float32List>? pieces;
      if (_eraserMode == EraserMode.partial) {
        // Cut along the centre line, widened by the stroke's typical half
        // width so the cut edge lands on the eraser's rim.
        pieces = eraseCircle(
          s.samples,
          s.length,
          InkStroke.stride,
          p.dx,
          p.dy,
          radius + (s.minWidth + s.maxWidth) / 4,
        );
        // Grazed the ink edge but not the centre line: keep it whole.
        if (pieces == null) continue;
      }
      changed = true;
      ops.add(_Op.remove(i, s));
      _strokes.removeAt(i);
      if (pieces == null) continue;
      for (var k = 0; k < pieces.length; k++) {
        final piece = InkStroke.piece(s, pieces[k]);
        ops.add(_Op.insert(i + k, piece));
        _strokes.insert(i + k, piece);
      }
    }
    if (changed) _strokesChanged();
  }

  void endErase() {
    final ops = _erasing;
    _erasing = null;
    if (ops == null || ops.isEmpty) return;
    _history.record(_Edit(this, ops));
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
    if (_moving) return;
    clearSelection();
    if (_strokes.isEmpty) return;
    _history.execute(
      _Edit(this, [
        for (var i = _strokes.length - 1; i >= 0; i--)
          _Op.remove(i, _strokes[i]),
      ]),
    );
    _historyChanged();
  }

  // History.

  bool get _busy =>
      live.stroke != null || _erasing != null || _moving || live.lasso != null;

  void undo() {
    if (_busy || !_history.canUndo) return;
    clearSelection();
    _history.undo();
    _historyChanged();
  }

  void redo() {
    if (_busy || !_history.canRedo) return;
    clearSelection();
    _history.redo();
    _historyChanged();
  }

  void _historyChanged() =>
      history.value = (undo: _history.canUndo, redo: _history.canRedo);

  // Raster cache.

  /// Appends one stroke: paints it onto the existing raster instead of
  /// redrawing the page.
  void _addStroke(InkStroke s) {
    _strokes.add(s);
    final old = _raster;
    if (old != null && !_retakeScheduled) {
      _raster = old.withStroke(s);
      old.dispose();
      notifyListeners();
    } else {
      _strokesChanged();
    }
  }

  /// Any other change: retake the raster once, before the next frame.
  /// Batches bursts such as an eraser crossing many strokes.
  void _strokesChanged() {
    if (_viewport.isEmpty || _retakeScheduled) return;
    _retakeScheduled = true;
    SchedulerBinding.instance
      ..scheduleFrameCallback((_) {
        _retakeScheduled = false;
        if (_disposed) return;
        _retakeRaster();
        notifyListeners();
      })
      ..scheduleFrame();
  }

  void _retakeRaster({double resolution = 1}) {
    _raster?.dispose();
    _raster = _strokes.isEmpty || _viewport.isEmpty
        ? null
        : InkRaster.take(
            _selectedSet.isEmpty
                ? _strokes
                : [
                    for (final s in _strokes)
                      if (!_selectedSet.contains(s)) s,
                  ],
            _camera,
            _viewport,
            _pixelRatio,
            resolution: resolution,
          );
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _raster?.dispose();
    live.dispose();
    history.dispose();
    selectionBounds.dispose();
    super.dispose();
  }
}

/// One list edit: insert or remove [stroke] at [index].
class _Op {
  _Op.insert(this.index, this.stroke) : insert = true;
  _Op.remove(this.index, this.stroke) : insert = false;

  final bool insert;
  final int index;
  final InkStroke stroke;

  void apply(List<InkStroke> list) =>
      insert ? list.insert(index, stroke) : list.removeAt(index);

  void revert(List<InkStroke> list) =>
      insert ? list.removeAt(index) : list.insert(index, stroke);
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

/// Moves a set of strokes by a page-space offset.
class _Move implements Command {
  _Move(this.ink, this.strokes, this.offset);

  final InkBuffer ink;
  final List<InkStroke> strokes;
  final Offset offset;

  @override
  void apply() => _shift(offset);

  @override
  void revert() => _shift(-offset);

  void _shift(Offset d) {
    for (final s in strokes) {
      s.translate(d.dx, d.dy);
    }
    ink._strokesChanged();
  }
}

/// A sequence of inserts and removes, replayed forwards to apply and
/// backwards to revert, so stacking order is restored exactly.
class _Edit implements Command {
  _Edit(this.ink, this.ops);

  final InkBuffer ink;
  final List<_Op> ops;

  @override
  void apply() {
    for (final op in ops) {
      op.apply(ink._strokes);
    }
    ink._strokesChanged();
  }

  @override
  void revert() {
    for (final op in ops.reversed) {
      op.revert(ink._strokes);
    }
    ink._strokesChanged();
  }
}
