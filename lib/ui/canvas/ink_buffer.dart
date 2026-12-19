import 'dart:typed_data';

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/commands/command.dart';
import 'package:waltzjotter/domain/commands/command_stack.dart';
import 'package:waltzjotter/domain/commands/edit_page.dart';
import 'package:waltzjotter/domain/commands/move_objects.dart';
import 'package:waltzjotter/domain/commands/page_op.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/geometry/erase_circle.dart';
import 'package:waltzjotter/domain/geometry/lasso.dart';
import 'package:waltzjotter/domain/geometry/shape_snap.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/ui/canvas/ink_raster.dart';
import 'package:waltzjotter/ui/canvas/live_ink.dart';
import 'package:waltzjotter/ui/canvas/painting/canvas_images.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// View model for one page's ink: the [page] content, its undo history,
/// and the cached raster the painters draw.
///
/// - [live] repaints alone while writing.
/// - Committed strokes are rasterised into [raster] for the current view
///   (culled to it). Painters draw the raster, so frame cost does not grow
///   with the page. A new stroke is painted onto the raster; anything else
///   schedules one retake for the next frame.
/// - Every edit to [page] goes through a domain command, so undo is exact.
class InkBuffer extends ChangeNotifier {
  InkBuffer({PageContent? page}) : page = page ?? PageContent() {
    CanvasImages.decoded.addListener(_contentChanged);
  }

  final live = LiveInk();
  final _history = CommandStack();

  /// The page being edited. Edit it only through this class.
  final PageContent page;

  /// Bumped after every edit, undo and redo: listen to it to autosave.
  final revision = ValueNotifier<int>(0);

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
  List<PageOp>? _erasing;
  EraserMode _eraserMode = EraserMode.stroke;

  /// The page's strokes, bottom to top. A snapshot.
  List<Stroke> get strokes => List.unmodifiable(page.strokes);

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
    if (page.objects.isNotEmpty &&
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

  /// Replaces the page's content and clears history. Strokes must be
  /// sealed.
  void load(Iterable<CanvasObject> objects) {
    _setSelection(const [], retake: false);
    page.objects
      ..clear()
      ..addAll(objects);
    _history.clear();
    _historyChanged();
    _contentChanged();
  }

  // Selection.

  /// Selection bounds in page coordinates while idle; null when nothing is
  /// selected or while dragging. Drives the floating selection actions.
  final selectionBounds = ValueNotifier<Rect?>(null);

  Set<CanvasObject> _selectedSet = Set.identity();
  bool _moving = false;

  /// A stroke is selected when at least this share of it is inside the loop.
  static const double _lassoShare = 0.5;

  bool get hasSelection => live.selected.isNotEmpty;

  /// Selected objects, bottom to top.
  List<CanvasObject> get selected => live.selected;

  void select(List<CanvasObject> objects) {
    commit();
    _setSelection(objects);
  }

  /// The topmost object within [slop] page units of [p], if any.
  CanvasObject? hitObject(Offset p, double slop) {
    for (final o in page.objects.reversed) {
      final hit = switch (o) {
        final Stroke s => s.hit(p.dx, p.dy, slop),
        final ShapeObj s => s.box.contains(p.dx, p.dy, slop + s.strokeWidth),
        final BoxedObject b => b.box.contains(p.dx, p.dy, slop),
      };
      if (hit) return o;
    }
    return null;
  }

  /// [hit], plus, for a sticky note, the strokes above it that lie wholly
  /// on it, so ink written on a note moves, turns and deletes with it.
  // shortcut: tests stroke corners, so ink in a turned note's corners stays
  // behind; group strokes with ids if users notice.
  List<CanvasObject> withInkOn(CanvasObject hit) {
    if (hit is! StickyNote) return [hit];
    final box = hit.box;
    bool on(Bounds b) =>
        box.contains(b.left, b.top) &&
        box.contains(b.right, b.top) &&
        box.contains(b.left, b.bottom) &&
        box.contains(b.right, b.bottom);
    final objects = page.objects;
    return [
      hit,
      for (final o in objects.skip(objects.indexOf(hit) + 1))
        if (o is Stroke && on(o.sampleBounds)) o,
    ];
  }

  /// Adds [o] on top, undoably, and selects it.
  void insert(CanvasObject o) {
    commit();
    clearSelection();
    _execute(EditPage.add(page, [o]));
    _setSelection([o]);
  }

  /// Shows [copies] (one per selected object, in order) in place of the
  /// selection while a resize or rotate is dragged; null stops showing.
  void previewSelection(List<CanvasObject>? copies) {
    live
      ..preview = copies
      ..changed();
    selectionBounds.value = copies == null ? _selectionBounds()?.rect : null;
  }

  /// Replaces the selected [objects] with [result] on top, as one undo
  /// step, and selects it. Used to turn handwriting into text.
  void replaceWith(List<CanvasObject> objects, CanvasObject result) {
    _setSelection(const [], retake: false);
    final remove = EditPage.remove(page, objects).ops;
    _execute(
      EditPage(page, [
        ...remove,
        PageOp.insert(page.objects.length - remove.length, result),
      ]),
    );
    _setSelection([result]);
  }

  /// Swaps each selected object for its counterpart in [copies], undoably,
  /// and selects the copies.
  void replaceSelection(List<CanvasObject> copies) {
    final before = live.selected;
    assert(before.length == copies.length, 'one copy per selected object');
    live.preview = null;
    _execute(
      EditPage.replace(page, {
        for (var i = 0; i < before.length; i++) before[i]: copies[i],
      }),
    );
    _setSelection(copies);
  }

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
    Bounds? area;
    for (final screen in loop) {
      final p = toPage(screen);
      poly
        ..add(p.dx)
        ..add(p.dy);
      final b = Bounds(p.dx, p.dy, p.dx, p.dy);
      area = area?.union(b) ?? b;
    }
    final reach = area!.inflate(1);
    _setSelection([
      for (final o in page.objects)
        if (switch (o) {
          final Stroke s =>
            s.sampleBounds.overlaps(reach) &&
                fractionInside(s.samples, s.length, Stroke.stride, poly) >=
                    _lassoShare,
          // Boxed objects: selected when their centre is inside.
          final BoxedObject b =>
            fractionInside(
                  Float32List.fromList([b.box.centreX, b.box.centreY, 0, 0]),
                  1,
                  Stroke.stride,
                  poly,
                ) >
                0,
        })
          o,
    ]);
  }

  void clearSelection() {
    if (live.selected.isEmpty) return;
    _setSelection(const []);
  }

  /// Whether page point [p] is on the selection (its bounds, padded by
  /// [slop] page units), so a drag there moves it.
  bool selectionContains(Offset p, double slop) {
    final b = _selectionBounds();
    return b != null && b.inflate(slop).contains(p.dx, p.dy);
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
      _execute(MoveObjects(live.selected, offset.dx, offset.dy));
    }
    selectionBounds.value = _selectionBounds()?.rect;
    live.changed();
  }

  /// Removes the selected strokes, undoably.
  void deleteSelection() {
    if (live.selected.isEmpty || _moving) return;
    final selected = live.selected;
    _setSelection(const [], retake: false);
    _execute(EditPage.remove(page, selected));
  }

  void _setSelection(List<CanvasObject> objects, {bool retake = true}) {
    live
      ..selected = objects
      ..preview = null
      ..selectionOffset = Offset.zero
      ..changed();
    _selectedSet = Set.identity()..addAll(objects);
    selectionBounds.value = _selectionBounds()?.rect;
    // Selected strokes leave the raster and draw on the live layer.
    if (retake) _contentChanged();
  }

  Bounds? _selectionBounds() {
    final selected = live.selected;
    if (selected.isEmpty) return null;
    var b = selected.first.bounds;
    for (final s in selected.skip(1)) {
      b = b.union(s.bounds);
    }
    return b;
  }

  // Text editing.

  /// Object whose text is being edited in an overlay: hidden from the
  /// raster meanwhile. May be a new draft not yet on the page.
  BoxedObject? _editing;

  BoxedObject? get editing => _editing;

  void beginEdit(BoxedObject o) {
    commit();
    clearSelection();
    _editing = o;
    _contentChanged();
  }

  /// Ends editing with [result]: the edited object, or null to remove it.
  /// A draft that was never on the page is added; nothing changed leaves
  /// no undo step.
  void endEdit(BoxedObject? result) {
    final original = _editing;
    _editing = null;
    if (original == null) return;
    final onPage = page.objects.contains(original);
    if (onPage && result == null) {
      _execute(EditPage.remove(page, [original]));
    } else if (onPage && result != original) {
      _execute(EditPage.replace(page, {original: result!}));
    } else if (!onPage && result != null) {
      _execute(EditPage.add(page, [result]));
    } else {
      _contentChanged();
    }
  }

  // Drawing.

  void begin(Stroke s, Offset p, double pressure, Duration t) {
    commit();
    clearSelection();
    s.add(p.dx, p.dy, pressure, t);
    live
      ..stroke = s
      ..changed();
  }

  void extend(Offset p, double pressure, Duration t) {
    final s = live.stroke;
    // A snapped stroke is final until the pen lifts.
    if (s == null || s.isSealed) return;
    s.add(p.dx, p.dy, pressure, t);
    live.changed();
  }

  /// Swaps the live stroke for the clean line, ellipse or rectangle it
  /// looks like, if any. The pen lifting then commits it as usual, so
  /// drawing and snapping are one undo step.
  void snapLive() {
    final s = live.stroke;
    if (s == null || s.isSealed) return;
    final clean = snapShape(
      s.samples,
      s.length,
      minSize: 24 * s.unit,
      step: 2 * s.unit,
      pressure: s.averagePressure,
    );
    if (clean == null) return;
    live
      ..stroke = Stroke.sealed(
        brush: s.brush,
        color: s.color,
        minWidth: s.minWidth,
        maxWidth: s.maxWidth,
        unit: s.unit,
        samples: clean,
      )
      ..changed();
  }

  /// Finishes the live stroke and records it for undo.
  void commit() {
    final s = live.stroke;
    if (s == null) return;
    live
      ..stroke = null
      ..changed();
    s.seal();
    _history.record(EditPage(page, [PageOp.insert(page.objects.length, s)]));
    page.objects.add(s);
    _paintOnRaster(s);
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
    final objects = page.objects;
    var changed = false;
    // From the top, so lower indices stay valid while editing.
    for (var i = objects.length - 1; i >= 0; i--) {
      final s = objects[i];
      if (s is! Stroke || !s.hit(p.dx, p.dy, radius)) continue;
      List<Float32List>? pieces;
      if (_eraserMode == EraserMode.partial) {
        // Cut along the centre line, widened by the stroke's typical half
        // width so the cut edge lands on the eraser's rim.
        pieces = eraseCircle(
          s.samples,
          s.length,
          Stroke.stride,
          p.dx,
          p.dy,
          radius + (s.minWidth + s.maxWidth) / 4,
        );
        // Grazed the ink edge but not the centre line: keep it whole.
        if (pieces == null) continue;
      }
      changed = true;
      final remove = PageOp.remove(i, s);
      ops.add(remove);
      remove.apply(objects);
      if (pieces == null) continue;
      for (var k = 0; k < pieces.length; k++) {
        final insert = PageOp.insert(i + k, s.piece(pieces[k]));
        ops.add(insert);
        insert.apply(objects);
      }
    }
    if (changed) _contentChanged();
  }

  void endErase() {
    final ops = _erasing;
    _erasing = null;
    if (ops == null || ops.isEmpty) return;
    _history.record(EditPage(page, ops));
    _historyChanged();
  }

  void setCursor(Offset? p, double radius) {
    if (live.cursor == p && live.cursorRadius == radius) return;
    live
      ..cursor = p
      ..cursorRadius = radius
      ..changed();
  }

  /// Removes everything on the page, undoably.
  void clear() {
    commit();
    if (_moving) return;
    clearSelection();
    if (page.objects.isEmpty) return;
    _execute(EditPage.clear(page));
  }

  // History.

  bool get _busy =>
      live.stroke != null ||
      _erasing != null ||
      _moving ||
      live.lasso != null ||
      live.preview != null ||
      _editing != null;

  void undo() {
    if (_busy || !_history.canUndo) return;
    clearSelection();
    _history.undo();
    _contentChanged();
    _historyChanged();
  }

  void redo() {
    if (_busy || !_history.canRedo) return;
    clearSelection();
    _history.redo();
    _contentChanged();
    _historyChanged();
  }

  void _execute(Command c) {
    _history.execute(c);
    _contentChanged();
    _historyChanged();
  }

  void _historyChanged() {
    history.value = (undo: _history.canUndo, redo: _history.canRedo);
    revision.value++;
  }

  // Raster cache.

  /// A stroke was just added on top: paint it onto the existing raster
  /// instead of redrawing the page.
  void _paintOnRaster(Stroke s) {
    final old = _raster;
    if (old != null && !_retakeScheduled) {
      _raster = old.withObject(s);
      old.dispose();
      notifyListeners();
    } else {
      _contentChanged();
    }
  }

  /// Any other change: retake the raster once, before the next frame.
  /// Batches bursts such as an eraser crossing many strokes.
  void _contentChanged() {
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
    final objects = page.objects.where(
      (o) => !_selectedSet.contains(o) && !identical(o, _editing),
    );
    _raster = page.objects.isEmpty || _viewport.isEmpty
        ? null
        : InkRaster.take(
            objects,
            _camera,
            _viewport,
            _pixelRatio,
            resolution: resolution,
            dark: _dark,
          );
  }

  bool _dark = false;

  /// Paints ink for dark paper (near-black ink shows near-white).
  bool get dark => _dark;
  set dark(bool value) {
    if (value == _dark) return;
    _dark = value;
    live.changed();
    _contentChanged();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    CanvasImages.decoded.removeListener(_contentChanged);
    _raster?.dispose();
    live.dispose();
    history.dispose();
    revision.dispose();
    selectionBounds.dispose();
    super.dispose();
  }
}
