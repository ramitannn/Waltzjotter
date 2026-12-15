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

/// The page drawn on paper colour (dark paper and ink if [dark], see
/// `inkColor`), cropped to its content plus a margin:
/// [pixelsPerUnit] image pixels per page unit, less if the longer side
/// would pass [maxSide] pixels. Also returns the cropped area's size in
/// page units. Null when the page is empty. Dispose the image.
Future<({ui.Image image, double width, double height})?> renderPage(
  PageContent page, {
  required double pixelsPerUnit,
  required int maxSide,
  bool dark = false,
}) async {
  Bounds? content;
  for (final o in page.objects) {
    content = content?.union(o.bounds) ?? o.bounds;
  }
  if (content == null) return null;
  await CanvasImages.ensure(
    page.objects.whereType<ImageObj>().map((i) => i.imageId),
  );
  final area = content.inflate(32);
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
    paintObject(canvas, o, map, dark: dark);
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

/// The page as a one-page PDF; see [renderPage]. One page unit prints as
/// one 96 dpi pixel, scaled down if the page would pass PDF's 200 inch
/// limit.
Future<Uint8List?> pagePdf(
  PageContent page, {
  double pixelsPerUnit = 3,
  int maxSide = 6000,
}) async {
  final r = await renderPage(
    page,
    pixelsPerUnit: pixelsPerUnit,
    maxSide: maxSide,
  );
  if (r == null) return null;
  final image = r.image;
  final width = image.width;
  final height = image.height;
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();

  // Paper is opaque, so dropping alpha loses nothing.
  final rgb = Uint8List(width * height * 3);
  for (var i = 0, o = 0; o < rgb.length; i += 4, o += 3) {
    rgb[o] = rgba[i];
    rgb[o + 1] = rgba[i + 1];
    rgb[o + 2] = rgba[i + 2];
  }

  const pointsPerUnit = 0.75; // 72 points per inch / 96 units per inch
  final longest = math.max(r.width, r.height);
  final shrink = math.min(1, 14400 / (longest * pointsPerUnit));
  return PdfWriter.imagePage(
    width: width,
    height: height,
    rgb: rgb,
    pageWidth: r.width * pointsPerUnit * shrink,
    pageHeight: r.height * pointsPerUnit * shrink,
  );
}
