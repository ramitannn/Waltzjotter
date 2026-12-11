import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';

void main() {
  group('Bounds', () {
    const a = Bounds(0, 0, 10, 10);

    test('overlap excludes touching edges', () {
      expect(a.overlaps(const Bounds(5, 5, 15, 15)), isTrue);
      expect(a.overlaps(const Bounds(10, 0, 20, 10)), isFalse);
    });

    test('union, inflate and translate', () {
      expect(a.union(const Bounds(-5, 2, 3, 20)), const Bounds(-5, 0, 10, 20));
      expect(a.inflate(1), const Bounds(-1, -1, 11, 11));
      expect(a.translate(2, -3), const Bounds(2, -3, 12, 7));
    });

    test('contains includes edges', () {
      expect(a.contains(10, 0), isTrue);
      expect(a.contains(10.1, 0), isFalse);
    });
  });
}
