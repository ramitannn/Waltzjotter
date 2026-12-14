import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/ruler.dart';

void main() {
  const flat = Ruler(x: 100, y: 100);

  test('edgeNear picks the nearer edge within reach', () {
    expect(flat.edgeNear(100, 60, 24), -1); // 4 px above the top edge
    expect(flat.edgeNear(100, 110, 24), 1); // on the body, below centre
    expect(flat.edgeNear(100, 200, 24), isNull); // too far
    expect(flat.edgeNear(100 + Ruler.length, 100, 24), isNull); // past end
  });

  test('snap lands on the edge, gap outside it', () {
    final p = flat.snap(150, 55, -1, 2);
    expect(p.x, closeTo(150, 1e-9));
    expect(p.y, closeTo(100 - Ruler.width / 2 - 2, 1e-9));

    const turned = Ruler(x: 0, y: 0, angle: math.pi / 2);
    final q = turned.snap(10, 80, 1, 0);
    expect(q.x, closeTo(-Ruler.width / 2, 1e-9));
    expect(q.y, closeTo(80, 1e-9));
  });

  test('transformed moves, turns about the drag point and snaps', () {
    final moved = flat.transformed((x: 0, y: 0), (x: 10, y: 5), 0);
    expect((moved.x, moved.y, moved.angle), (110, 105, 0));

    final turned = flat.transformed((x: 100, y: 100), (x: 100, y: 100), 0.3);
    expect(turned.angle, closeTo(0.3, 1e-9));

    final near45 = flat.transformed(
      (x: 100, y: 100),
      (x: 100, y: 100),
      math.pi / 4 + 0.02,
    );
    expect(near45.angle, closeTo(math.pi / 4, 1e-9));
    expect(near45.degrees, 45);
  });

  test('degrees ignore direction', () {
    expect(const Ruler(x: 0, y: 0, angle: math.pi).degrees, 0);
    expect(const Ruler(x: 0, y: 0, angle: -math.pi / 4).degrees, 135);
  });
}
