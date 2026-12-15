import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/painting/page_render.dart';

void main() {
  testWidgets('an empty page has no PDF; ink gives one cropped page', (
    tester,
  ) async {
    await tester.runAsync(() async {
      expect(await pagePdf(PageContent()), isNull);

      final line = Stroke.sealed(
        brush: StrokeBrush.pen,
        color: 0xFF000000,
        minWidth: 2,
        maxWidth: 4,
        unit: 1,
        samples: Float32List.fromList([0, 0, 1, 0, 200, 0, 1, 50]),
      );
      final pdf = await pagePdf(PageContent([line]));
      final text = latin1.decode(pdf!);
      expect(text, startsWith('%PDF-1.4'));
      // 200 + 4 wide plus 32 margin each side, at 0.75 pt per unit.
      expect(text, contains('/MediaBox [0 0 201.00 51.00]'));

      final png = await pageThumbnail(PageContent([line]));
      expect(png!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(await pageThumbnail(PageContent()), isNull);
    });
  });

  testWidgets('a dark render uses dark paper and light ink', (tester) async {
    await tester.runAsync(() async {
      final line = Stroke.sealed(
        brush: StrokeBrush.pen,
        color: 0xFF000000,
        minWidth: 8,
        maxWidth: 8,
        unit: 1,
        samples: Float32List.fromList([0, 0, 1, 0, 100, 0, 1, 50]),
      );
      Future<List<int>> pixels({required bool dark}) async {
        final r = (await renderPage(
          PageContent([line]),
          pixelsPerUnit: 1,
          maxSide: 480,
          dark: dark,
        ))!;
        final rgba = (await r.image.toByteData())!.buffer.asUint8List();
        final w = r.image.width;
        final mid = (r.image.height ~/ 2) * w + w ~/ 2;
        r.image.dispose();
        // Corner (paper) red, then the middle of the line (ink) red.
        return [rgba[0], rgba[mid * 4]];
      }

      final light = await pixels(dark: false);
      final dark = await pixels(dark: true);
      expect(light[0], greaterThan(240)); // light paper
      expect(light[1], lessThan(40)); // black ink
      expect(dark[0], lessThan(40)); // dark paper
      expect(dark[1], greaterThan(220)); // ink shows near-white
    });
  });
}
