import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/data/services/pdf_writer.dart';

void main() {
  test('one image page with a valid xref', () {
    final rgb = Uint8List.fromList(List.generate(2 * 3 * 3, (i) => i * 10));
    final pdf = PdfWriter.imagePage(
      width: 2,
      height: 3,
      rgb: rgb,
      pageWidth: 150,
      pageHeight: 225,
    );
    final text = latin1.decode(pdf);
    expect(text, startsWith('%PDF-1.4'));
    expect(text, endsWith('%%EOF\n'));
    expect(text, contains('/MediaBox [0 0 150.00 225.00]'));

    // startxref points at the xref table, and each entry at its object.
    final xref = int.parse(
      RegExp(r'startxref\n(\d+)').firstMatch(text)!.group(1)!,
    );
    expect(text.substring(xref), startsWith('xref\n0 6\n'));
    final entries = RegExp(r'(\d{10}) 00000 n')
        .allMatches(text.substring(xref))
        .toList();
    expect(entries, hasLength(5));
    for (var i = 0; i < 5; i++) {
      final at = int.parse(entries[i].group(1)!);
      expect(text.substring(at), startsWith('${i + 1} 0 obj'));
    }

    // The image stream inflates back to the pixels.
    final start = text.indexOf('stream\n', text.indexOf('/Subtype /Image')) + 7;
    final length = int.parse(
      RegExp(r'/FlateDecode /Length (\d+)').firstMatch(text)!.group(1)!,
    );
    expect(
      ZLibCodec().decode(pdf.sublist(start, start + length)),
      orderedEquals(rgb),
    );
  });
}
