import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/ink_stroke.dart';

/// The fast-changing layer: the stroke in progress and the eraser cursor.
/// Repaints on its own so committed ink is never redrawn while writing.
class LiveInk extends ChangeNotifier {
  InkStroke? stroke;

  /// Eraser cursor in screen coordinates.
  Offset? cursor;
  double cursorRadius = 0;

  void changed() => notifyListeners();
}
