import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/selection_frame.dart';

void main() {
  final note = StickyNote(box: const Box(x: 0, y: 0, width: 100, height: 100));
  final image = ImageObj(
    box: const Box(x: 0, y: 0, width: 200, height: 100),
    imageId: 'a.png',
  );
  final stroke = Stroke.sealed(
    brush: StrokeBrush.pen,
    color: 0xFF000000,
    minWidth: 2,
    maxWidth: 2,
    unit: 1,
    samples: Float32List.fromList([0, 0, 1, 0, 99, 0, 1, 10]),
  );

  test('one note resizes freely; an image keeps its aspect', () {
    final n =
        resizedCopies([note], const Offset(150, 60)).single as BoxedObject;
    expect([n.box.x, n.box.y, n.box.width, n.box.height], [0, 0, 150, 60]);

    final i =
        resizedCopies([image], const Offset(400, 50)).single as BoxedObject;
    expect([i.box.width, i.box.height], [400, 200]);
  });

  test('a mixed selection scales uniformly about its top-left', () {
    final copies = resizedCopies([note, stroke], const Offset(200, 202));
    final n = copies[0] as StickyNote;
    expect(n.box.width, closeTo(200, 1e-6));
    expect(n.box.x, closeTo(1, 1e-6)); // frame starts at -1: stroke width
    final s = copies[1] as Stroke;
    expect(s.maxWidth, closeTo(4, 1e-6)); // ink scales with it
  });

  test('rotating sweeps the angle about the frame centre', () {
    final n =
        rotatedCopies(
              [note],
              const Offset(50, -50),
              const Offset(150, 50),
            ).single
            as StickyNote;
    expect(n.box.rotation, closeTo(math.pi / 2, 1e-9));
    expect(n.box.centreX, closeTo(50, 1e-9));
  });

  test('handles are found on screen', () {
    const cam = Camera(x: 10, y: 10, scale: 2);
    final f = selectionFrame([note]);
    // Bottom-right corner: page (100, 100) -> screen (210, 210).
    expect(handleAt(const Offset(212, 208), f, cam, 14), FrameHandle.resize);
    // Rotate knob: above the top edge's middle.
    expect(
      handleAt(const Offset(110, 10 - kRotateHandleGap), f, cam, 14),
      FrameHandle.rotate,
    );
    expect(handleAt(const Offset(110, 110), f, cam, 14), isNull);
  });
}
