import 'dart:math' as math;
import 'dart:typed_data';

import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/similarity.dart';
import 'package:waltzjotter/domain/geometry/stroke_outline.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

part 'boxed_object.dart';
part 'image_obj.dart';
part 'shape_obj.dart';
part 'sticky_note.dart';
part 'stroke.dart';
part 'text_block.dart';

/// Anything on a page, in page coordinates.
///
/// Sealed so serialisation and painting switch over every type. Objects
/// compare by identity: commands and selections refer to the exact object,
/// and two identical strokes are still two strokes.
sealed class CanvasObject {
  /// Page-space bounds of everything the object draws.
  Bounds get bounds;

  /// Moves the object in place. Drags use this rather than copying every
  /// object on every move; `MoveObjects` makes it undoable.
  void translate(double dx, double dy);

  /// A transformed copy; this object is unchanged. Undo swaps the two, so
  /// repeated undo and redo never accumulate rounding drift.
  CanvasObject transformed(Similarity t);
}
