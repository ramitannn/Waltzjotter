import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';

void main() {
  test('inkColor shows near-black ink near-white on dark paper only', () {
    const black = 0xFF1C1C1E;
    const blue = 0xFF0A84FF;
    expect(inkColor(black), const Color(black));
    expect(inkColor(black, dark: true), const Color(0xFFF2F2F7));
    expect(inkColor(blue, dark: true), const Color(blue));
    // Keeps the ink's own transparency.
    expect(inkColor(0x80000000, dark: true).a, closeTo(0x80 / 255, 1e-3));
  });
}
