import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/data/services/page_codec.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

/// Every stored field of [o], for deep comparison (objects compare by
/// identity).
Object describe(CanvasObject o) => switch (o) {
  Stroke() => [
    'stroke',
    o.brush,
    o.color,
    o.minWidth,
    o.maxWidth,
    o.unit,
    o.shadePressure,
    o.samples.toList(),
  ],
  TextBlock() => ['text', o.box, o.text, o.color, o.fontSize],
  StickyNote() => ['sticky', o.box, o.text, o.color],
  ShapeObj() => [
    'shape',
    o.box,
    o.kind,
    o.strokeColor,
    o.strokeWidth,
    o.fillColor,
  ],
  ImageObj() => ['image', o.box, o.imageId],
};

List<Object> describePage(PageContent p) => p.objects.map(describe).toList();

Stroke wavy(math.Random rng, StrokeBrush brush, int samples) {
  final s = Stroke(
    brush: brush,
    color: 0xFF000000 | rng.nextInt(0xFFFFFF),
    minWidth: 1 / 3,
    maxWidth: 4.7,
    unit: 1 / 1.37,
  );
  for (var i = 0; i < samples; i++) {
    s.add(
      i * 1.5 + rng.nextDouble(),
      math.sin(i * 0.3) * 9 - 1e5,
      rng.nextDouble(),
      Duration(microseconds: 123456 + i * 7001),
    );
  }
  return s..seal();
}

PageContent everything() {
  final rng = math.Random(7);
  final pencil = wavy(rng, StrokeBrush.pencil, 50);
  const frame = Box(x: -12.5, y: 3, width: 200, height: 80, rotation: 0.3);
  return PageContent([
    wavy(rng, StrokeBrush.pen, 120),
    pencil,
    pencil.piece(Float32List.fromList([1, 2, 0.3, 0, 4, 5, 0.6, 7])),
    TextBlock(box: frame, text: 'Groceries: café, naïve "quotes"\n2nd line'),
    StickyNote(box: frame, text: '', color: 0xFFB5EAD7),
    ShapeObj(box: frame, kind: ShapeKind.ellipse, fillColor: 0x80FF0000),
    ShapeObj(box: frame, kind: ShapeKind.arrow, strokeWidth: 0.25),
    ImageObj(box: frame, imageId: 'img-42'),
    wavy(rng, StrokeBrush.pen, 1),
    for (final b in StrokeBrush.values) wavy(rng, b, 5),
  ]);
}

void main() {
  group('PageCodec round trip', () {
    test('every object type survives exactly, in order', () {
      final page = everything();
      final back = PageCodec.decode(PageCodec.encode(page));
      expect(describePage(back), describePage(page));
    });

    test('an empty page', () {
      final back = PageCodec.decode(PageCodec.encode(PageContent()));
      expect(back.objects, isEmpty);
    });

    test('decoded strokes are sealed with bounds and shade', () {
      final page = everything();
      final back = PageCodec.decode(PageCodec.encode(page));
      final before = page.objects[2] as Stroke;
      final after = back.objects[2] as Stroke;
      expect(after.isSealed, isTrue);
      expect(after.sampleBounds, before.sampleBounds);
      expect(after.averagePressure, before.averagePressure);
    });

    test('decoded samples do not alias the input buffer', () {
      final bytes = PageCodec.encode(everything());
      final back = PageCodec.decode(bytes);
      final s = back.objects.first as Stroke;
      final x = s.x(0);
      bytes.fillRange(0, bytes.length, 0);
      expect(s.x(0), x);
    });

    test('works from an unaligned buffer, as a database blob may be', () {
      final bytes = PageCodec.encode(everything());
      final padded = Uint8List(bytes.length + 3)..setAll(3, bytes);
      final view = Uint8List.sublistView(padded, 3);
      final back = PageCodec.decode(view);
      expect(describePage(back), describePage(everything()));
    });

    test('records stay 8-byte aligned and strokes cost 16 bytes a sample', () {
      final s = wavy(math.Random(1), StrokeBrush.pen, 100);
      final bytes = PageCodec.encode(PageContent([s]));
      expect(bytes.length, 16 + 48 + 100 * 16);
      final note = PageCodec.encode(
        PageContent([
          StickyNote(box: const Box(x: 0, y: 0, width: 1, height: 1)),
        ]),
      );
      expect(note.length % 8, 0);
    });
  });

  group('PageCodec rejects bad data', () {
    test('wrong magic', () {
      final bytes = PageCodec.encode(PageContent())..[0] = 0x58;
      expect(() => PageCodec.decode(bytes), throwsFormatException);
    });

    test('a newer version', () {
      final bytes = PageCodec.encode(PageContent())..[4] = 99;
      expect(() => PageCodec.decode(bytes), throwsFormatException);
    });

    test('truncation anywhere', () {
      final bytes = PageCodec.encode(everything());
      for (var cut = 0; cut < bytes.length; cut += 37) {
        expect(
          () => PageCodec.decode(Uint8List.sublistView(bytes, 0, cut)),
          throwsFormatException,
          reason: 'cut at $cut',
        );
      }
    });

    test('an unknown object type in JSON', () {
      final page = PageContent([
        StickyNote(box: const Box(x: 0, y: 0, width: 1, height: 1)),
      ]);
      final bytes = PageCodec.encode(page);
      final text = String.fromCharCodes(bytes);
      final at = text.indexOf('sticky');
      bytes.setAll(at, 'sticks'.codeUnits);
      expect(() => PageCodec.decode(bytes), throwsFormatException);
    });
  });
}
