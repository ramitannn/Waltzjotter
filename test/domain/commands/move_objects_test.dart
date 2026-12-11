import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/commands/command_stack.dart';
import 'package:waltzjotter/domain/commands/move_objects.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

void main() {
  test('MoveObjects moves strokes and boxed objects in place', () {
    final s = Stroke(
      brush: StrokeBrush.pen,
      color: 0,
      minWidth: 1,
      maxWidth: 1,
      unit: 1,
    )..add(1, 2, 0.5, Duration.zero);
    final note = StickyNote(box: const Box(x: 0, y: 0, width: 5, height: 5));
    final stack = CommandStack()..execute(MoveObjects([s, note], 10, -4));

    expect((s.x(0), s.y(0)), (11, -2));
    expect(note.box.x, 10);
    expect(note.box.y, -4);

    stack.undo();
    expect((s.x(0), s.y(0)), (1, 2));
    expect(note.box, const Box(x: 0, y: 0, width: 5, height: 5));
  });
}
