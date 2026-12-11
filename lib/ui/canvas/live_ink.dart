import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';

/// The fast-changing layer: the stroke in progress, the eraser cursor, the
/// lasso being drawn and the current selection. Repaints on its own so
/// committed ink is never redrawn while writing or dragging.
class LiveInk extends ChangeNotifier {
  InkStroke? stroke;

  /// Eraser cursor in screen coordinates.
  Offset? cursor;
  double cursorRadius = 0;

  /// Lasso loop being drawn, in screen coordinates.
  List<Offset>? lasso;

  /// Selected strokes, bottom to top. Drawn here instead of in the raster
  /// so they can be dragged without retaking it.
  List<InkStroke> selected = const [];

  /// Drag offset applied to [selected] while moving, in page units.
  Offset selectionOffset = Offset.zero;

  void changed() => notifyListeners();
}
