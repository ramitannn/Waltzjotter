import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

/// Writes a PDF whose pages each show one RGB image filling the page.
/// Add pages with [addImagePage], then call [finish].
///
/// shortcut: pages are pictures, not vector ink, so text search and
/// infinite zoom are lost; switch to vector paths if exports need them.
class PdfWriter {
  // Compressed as added, so a long export never holds raw pixels for
  // more than one page.
  final _pages =
      <({int width, int height, List<int> pixels, String w, String h})>[];

  /// [rgb] holds [width] x [height] pixels, 3 bytes each, top row first.
  /// The page is [pageWidth] x [pageHeight] points (1/72 inch).
  void addImagePage({
    required int width,
    required int height,
    required Uint8List rgb,
    required double pageWidth,
    required double pageHeight,
  }) {
    assert(rgb.length == width * height * 3, 'rgb size mismatch');
    _pages.add((
      width: width,
      height: height,
      pixels: ZLibCodec().encode(rgb),
      w: pageWidth.toStringAsFixed(2),
      h: pageHeight.toStringAsFixed(2),
    ));
  }

  /// The finished file. Objects: 1 catalog, 2 page tree, then three per
  /// page (page, image, contents).
  Uint8List finish() {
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
    final kids = [for (var i = 0; i < _pages.length; i++) '${3 + i * 3} 0 R'];
    object(
      '<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${_pages.length} >>',
    );
    for (final p in _pages) {
      final n = offsets.length + 1;
      final draw = latin1.encode('q ${p.w} 0 0 ${p.h} 0 0 cm /Im0 Do Q\n');
      object(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${p.w} ${p.h}] '
        '/Resources << /XObject << /Im0 ${n + 1} 0 R >> >> '
        '/Contents ${n + 2} 0 R >>',
      );
      object(
        '<< /Type /XObject /Subtype /Image /Width ${p.width} '
        '/Height ${p.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 '
        '/Filter /FlateDecode /Length ${p.pixels.length} >>',
        p.pixels,
      );
      object('<< /Length ${draw.length} >>', draw);
    }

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
