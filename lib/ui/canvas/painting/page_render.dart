import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/services/pdf_writer.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/ui/canvas/painting/canvas_images.dart';
import 'package:waltzjotter/ui/canvas/painting/object_painting.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// The page's content bounds, or null when it is empty.
Bounds? contentBounds(PageContent page) {
  Bounds? content;
  for (final o in page.objects) {
    content = content?.union(o.bounds) ?? o.bounds;
  }
  return content;
}

/// The page drawn on paper colour (dark paper and ink if [dark], see
/// `inkColor`), cropped to [area], or to its content plus a margin:
/// [pixelsPerUnit] image pixels per page unit, less if the longer side
/// would pass [maxSide] pixels. Also returns the cropped area's size in
/// page units. Null when the page is empty. Dispose the image.
Future<({ui.Image image, double width, double height})?> renderPage(
  PageContent page, {
  required double pixelsPerUnit,
  required int maxSide,
  bool dark = false,
  Bounds? area,
}) async {
  area ??= contentBounds(page)?.inflate(32);
  if (area == null) return null;
  await CanvasImages.ensure(
    page.objects.whereType<ImageObj>().map((i) => i.imageId),
  );
  final w = area.right - area.left;
  final h = area.bottom - area.top;
  final scale = math.min(pixelsPerUnit, maxSide / math.max(w, h));

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(dark ? AppColors.darkCanvas : AppColors.canvas, BlendMode.src)
    ..scale(scale)
    ..translate(-area.left, -area.top);
  final map = (scale: scale, dx: -area.left * scale, dy: -area.top * scale);
  for (final o in page.objects) {
    if (o.bounds.overlaps(area)) paintObject(canvas, o, map, dark: dark);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    math.max(1, (w * scale).ceil()),
    math.max(1, (h * scale).ceil()),
  );
  picture.dispose();
  return (image: image, width: w, height: h);
}

/// A small PNG preview of the page for the library, or null if empty.
Future<Uint8List?> pageThumbnail(PageContent page, {bool dark = false}) async {
  final r = await renderPage(page, pixelsPerUnit: 1, maxSide: 480, dark: dark);
  if (r == null) return null;
  final png = await r.image.toByteData(format: ui.ImageByteFormat.png);
  r.image.dispose();
  return png!.buffer.asUint8List();
}

/// A4 in page units (96 per inch, 0.75 points each), from its size in
/// points: the sheet guide and the PDF's pages.
const double a4Short = 595.28 / 0.75;
const double a4Long = 841.89 / 0.75;

/// The page as a PDF of A4 sheets at print size: one page unit is one
/// 96 dpi pixel, so writing prints the size it was written. Sheets lie on
/// a fixed grid from the page origin, the same one the canvas shows as a
/// guide; sheets with nothing on them are left out. Each sheet is
/// rendered at [pixelsPerUnit] (2 is about 192 dpi), one at a time. Null
/// when empty.
Future<Uint8List?> pagePdf(
  PageContent page, {
  bool landscape = false,
  double pixelsPerUnit = 2,
}) async {
  final content = contentBounds(page);
  if (content == null) return null;
  const pointsPerUnit = 0.75; // 72 points per inch / 96 units per inch
  final tw = landscape ? a4Long : a4Short;
  final th = landscape ? a4Short : a4Long;

  final pdf = PdfWriter();
  for (var row = (content.top / th).floor(); row * th < content.bottom; row++) {
    for (
      var col = (content.left / tw).floor();
      col * tw < content.right;
      col++
    ) {
      final sheet = Bounds(col * tw, row * th, (col + 1) * tw, (row + 1) * th);
      if (!page.objects.any((o) => o.bounds.overlaps(sheet))) continue;
      final r = (await renderPage(
        page,
        pixelsPerUnit: pixelsPerUnit,
        maxSide: 1 << 30, // no cap: a sheet is a fixed size
        area: sheet,
      ))!;
      final image = r.image;
      final rgba = (await image.toByteData())!.buffer.asUint8List();
      // Paper is opaque, so dropping alpha loses nothing.
      final rgb = Uint8List(image.width * image.height * 3);
      for (var i = 0, o = 0; o < rgb.length; i += 4, o += 3) {
        rgb[o] = rgba[i];
        rgb[o + 1] = rgba[i + 1];
        rgb[o + 2] = rgba[i + 2];
      }
      pdf.addImagePage(
        width: image.width,
        height: image.height,
        rgb: rgb,
        pageWidth: tw * pointsPerUnit,
        pageHeight: th * pointsPerUnit,
      );
      image.dispose();
    }
  }
  return pdf.finish();
}
