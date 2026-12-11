import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';

void main() {
  group('Camera', () {
    test('identity maps screen to page unchanged', () {
      const cam = Camera();
      expect(cam.toPage(12, -7), (x: 12.0, y: -7.0));
    });

    test('toPage and toScreen are inverses', () {
      const cam = Camera(x: 40, y: -25, scale: 2.5);
      final page = cam.toPage(300, 180);
      final back = cam.toScreen(page.x, page.y);
      expect(back.x, closeTo(300, 1e-9));
      expect(back.y, closeTo(180, 1e-9));
    });

    test('pan moves the page with the finger', () {
      final cam = const Camera(scale: 2).panBy(10, -4);
      final p = cam.toScreen(0, 0);
      expect(p, (x: 10.0, y: -4.0));
      expect(cam.scale, 2);
    });

    test('zoomAt keeps the focal page point under the focal screen point', () {
      const cam = Camera(x: 15, y: 30, scale: 1.2);
      final before = cam.toPage(200, 120);
      final zoomed = cam.zoomAt(200, 120, 1.75);
      final after = zoomed.toPage(200, 120);
      expect(zoomed.scale, closeTo(2.1, 1e-9));
      expect(after.x, closeTo(before.x, 1e-9));
      expect(after.y, closeTo(before.y, 1e-9));
    });

    test('zoom clamps to the allowed range and keeps the focal point', () {
      const cam = Camera(scale: 4);
      final before = cam.toPage(50, 50);
      final zoomed = cam.zoomAt(50, 50, 100);
      expect(zoomed.scale, Camera.maxScale);
      final after = zoomed.toPage(50, 50);
      expect(after.x, closeTo(before.x, 1e-9));
      expect(after.y, closeTo(before.y, 1e-9));
      expect(cam.zoomAt(0, 0, 0.0001).scale, Camera.minScale);
    });

    test('zoomTo sets an absolute scale', () {
      final cam = const Camera(x: 5, y: 5, scale: 3.3).zoomTo(100, 100, 1);
      expect(cam.scale, 1);
    });

    test('value equality', () {
      expect(
        const Camera(x: 1, y: 2, scale: 3),
        const Camera(x: 1, y: 2, scale: 3),
      );
      expect(const Camera(x: 1), isNot(const Camera(x: 2)));
    });
  });
}
