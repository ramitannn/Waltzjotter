import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

/// Writes a one-page PDF that shows a single RGB image filling the page.
///
/// shortcut: the page is a picture, not vector ink, so text search and
/// infinite zoom are lost; switch to vector paths if exports need them.
abstract final class PdfWriter {
  /// [rgb] holds [width] x [height] pixels, 3 bytes each, top row first.
  /// The page is [pageWidth] x [pageHeight] points (1/72 inch).
  static Uint8List imagePage({
    required int width,
    required int height,
    required Uint8List rgb,
    required double pageWidth,
    required double pageHeight,
  }) {
    assert(rgb.length == width * height * 3, 'rgb size mismatch');
    final pixels = ZLibCodec().encode(rgb);
    final w = pageWidth.toStringAsFixed(2);
    final h = pageHeight.toStringAsFixed(2);
    final draw = latin1.encode('q $w 0 0 $h 0 0 cm /Im0 Do Q\n');

    final out = BytesBuilder(copy: false);
    final offsets = <int>[];
    void text(String s) => out.add(latin1.encode(s));
    void object(String dict, [List<int>? stream]) {
      offsets.add(out.length);
      text('${offsets.length} 0 obj\n$dict\n');
      if (stream != null) {
        text('stream\n');
        out.add(stream);
        text('\nendstream\n');
      }
      text('endobj\n');
    }

    // The binary comment tells tools the file holds binary data.
    text('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');
    object('<< /Type /Catalog /Pages 2 0 R >>');
    object('<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
    object(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] '
      '/Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>',
    );
    object(
      '<< /Type /XObject /Subtype /Image /Width $width /Height $height '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode '
      '/Length ${pixels.length} >>',
      pixels,
    );
    object('<< /Length ${draw.length} >>', draw);

    final xref = out.length;
    text('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      text('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    text(
      'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xref\n%%EOF\n',
    );
    return out.takeBytes();
  }
}
