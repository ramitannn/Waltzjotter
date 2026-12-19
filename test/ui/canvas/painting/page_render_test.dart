import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';
import 'package:waltzjotter/ui/canvas/painting/page_render.dart';

void main() {
  testWidgets('an empty page has no PDF; ink prints on A4 sheets', (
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
        samples: Float32List.fromList([100, 100, 1, 0, 300, 100, 1, 50]),
      );
      final pdf = await pagePdf(PageContent([line]));
      final text = latin1.decode(pdf!);
      expect(text, startsWith('%PDF-1.4'));
      // Content inside one sheet prints on one A4 page, portrait.
      expect(text, contains('/MediaBox [0 0 595.28 841.89]'));
      expect(text, contains('/Count 1'));

      // Sheets lie on a fixed grid; the empty ones between are left out.
      final far = Stroke.sealed(
        brush: StrokeBrush.pen,
        color: 0xFF000000,
        minWidth: 2,
        maxWidth: 4,
        unit: 1,
        samples: Float32List.fromList([3000, 100, 1, 0, 3100, 100, 1, 50]),
      );
      final wide = latin1.decode((await pagePdf(PageContent([line, far])))!);
      expect(wide, contains('/Count 2'));
      final turned = latin1.decode(
        (await pagePdf(PageContent([line, far]), landscape: true))!,
      );
      expect(turned, contains('/MediaBox [0 0 841.89 595.28]'));
      expect(turned, contains('/Count 2'));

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
