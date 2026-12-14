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

/// The page as a one-page PDF, cropped to its content plus a margin, on
/// paper colour. Null when the page is empty.
///
/// Rendered at [pixelsPerUnit] image pixels per page unit, less if the
/// longer side would pass [maxSide] pixels. One page unit prints as one
/// 96 dpi pixel, scaled down if the page would pass PDF's 200 inch limit.
Future<Uint8List?> pagePdf(
  PageContent page, {
  double pixelsPerUnit = 3,
  int maxSide = 6000,
}) async {
  Bounds? ink;
  for (final o in page.objects) {
    ink = ink?.union(o.bounds) ?? o.bounds;
  }
  if (ink == null) return null;
  await CanvasImages.ensure(
    page.objects.whereType<ImageObj>().map((i) => i.imageId),
  );
  final area = ink.inflate(32);
  final w = area.right - area.left;
  final h = area.bottom - area.top;
  final scale = math.min(pixelsPerUnit, maxSide / math.max(w, h));
  final width = math.max(1, (w * scale).ceil());
  final height = math.max(1, (h * scale).ceil());

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(AppColors.canvas, BlendMode.src)
    ..scale(scale)
    ..translate(-area.left, -area.top);
  final map = (scale: scale, dx: -area.left * scale, dy: -area.top * scale);
  for (final o in page.objects) {
    paintObject(canvas, o, map);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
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
  final shrink = math.min(1, 14400 / (math.max(w, h) * pointsPerUnit));
  return PdfWriter.imagePage(
    width: width,
    height: height,
    rgb: rgb,
    pageWidth: w * pointsPerUnit * shrink,
    pageHeight: h * pointsPerUnit * shrink,
  );
}
