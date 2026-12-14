import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/bounds.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/ui/canvas/painting/object_painting.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';

/// Committed ink rasterised at one camera, with a margin around the
/// viewport so panning has pixels to reveal.
///
/// Drawing one image costs the same however many strokes the page holds,
/// so pan, zoom and live writing stay smooth. While the camera moves the
/// image is transformed, and any retake is at reduced resolution to keep
/// GPU memory down; once the camera settles the owner retakes it crisp.
class InkRaster {
  InkRaster._(
    this.image,
    this.camera,
    this.viewport,
    this.devicePixelRatio,
    this.renderRatio,
    this.marginPx,
    this.dark,
  );

  /// Rasterises [objects] (page coordinates, bottom to top) as seen
  /// through [camera]. Only objects overlapping the raster are drawn.
  /// [resolution] below 1 renders fewer pixels, for use while moving.
  factory InkRaster.take(
    Iterable<CanvasObject> objects,
    Camera camera,
    Size viewport,
    double devicePixelRatio, {
    double resolution = 1,
    bool dark = false,
  }) {
    final ratio = devicePixelRatio * resolution;
    // Whole pixels, so an unmoved full-resolution raster maps 1:1.
    final margin = Offset(
      (viewport.width * _margin * ratio).roundToDouble(),
      (viewport.height * _margin * ratio).roundToDouble(),
    );
    final width = (viewport.width * ratio + margin.dx * 2).ceil();
    final height = (viewport.height * ratio + margin.dy * 2).ceil();

    // The raster's area in page coordinates, for culling.
    final mx = margin.dx / ratio;
    final my = margin.dy / ratio;
    final area = Bounds(
      (-mx - camera.x) / camera.scale,
      (-my - camera.y) / camera.scale,
      (viewport.width + mx - camera.x) / camera.scale,
      (viewport.height + my - camera.y) / camera.scale,
    );

    final recorder = ui.PictureRecorder();
    final canvas = _pageTransform(Canvas(recorder), camera, ratio, margin);
    final map = _pageMap(camera, ratio, margin);
    for (final o in objects) {
      if (o.bounds.overlaps(area)) paintObject(canvas, o, map, dark: dark);
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return InkRaster._(
      image,
      camera,
      viewport,
      devicePixelRatio,
      ratio,
      margin,
      dark,
    );
  }

  /// Margin on each side, as a fraction of the viewport. Every retake
  /// allocates a buffer this size and the GPU driver pools freed buffers,
  /// so this trades pan headroom against memory.
  static const double _margin = 0.25;

  /// Zooming in further than this past the raster looks soft, so retake.
  static const double _maxStretch = 1.6;

  final ui.Image image;
  final Camera camera;
  final Size viewport;
  final double devicePixelRatio;

  /// Image pixels per logical pixel; below [devicePixelRatio] when taken
  /// at reduced resolution.
  final double renderRatio;

  /// Margin in image pixels.
  final Offset marginPx;

  /// Painted for dark paper.
  final bool dark;

  /// True when taken at full resolution for its camera.
  bool get isFull => renderRatio == devicePixelRatio;

  static Canvas _pageTransform(
    Canvas canvas,
    Camera camera,
    double ratio,
    Offset margin,
  ) => canvas
    ..translate(margin.dx, margin.dy)
    ..scale(ratio)
    ..translate(camera.x, camera.y)
    ..scale(camera.scale);

  /// Device pixels in the image for the same transform as
  /// [_pageTransform], for brush shaders.
  static PageMap _pageMap(Camera camera, double ratio, Offset margin) => (
    scale: ratio * camera.scale,
    dx: margin.dx + ratio * camera.x,
    dy: margin.dy + ratio * camera.y,
  );

  /// A new raster with [object] painted over this one. Cheap: nothing
  /// else is redrawn. The caller disposes this raster.
  InkRaster withObject(CanvasObject object) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawImage(
        image,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.none,
      );
    paintObject(
      _pageTransform(canvas, camera, renderRatio, marginPx),
      object,
      _pageMap(camera, renderRatio, marginPx),
      dark: dark,
    );
    final picture = recorder.endRecording();
    final next = picture.toImageSync(image.width, image.height);
    picture.dispose();
    return InkRaster._(
      next,
      camera,
      viewport,
      devicePixelRatio,
      renderRatio,
      marginPx,
      dark,
    );
  }

  /// Whether this raster can stand in for the view at [now] without
  /// revealing an edge or looking soft.
  bool covers(Camera now, Size viewport, double devicePixelRatio) {
    if (viewport != this.viewport ||
        devicePixelRatio != this.devicePixelRatio) {
      return false;
    }
    final k = now.scale / camera.scale;
    if (k > _maxStretch) return false;
    // View corners in this raster's screen space.
    final left = -now.x / k + camera.x;
    final top = -now.y / k + camera.y;
    final right = (viewport.width - now.x) / k + camera.x;
    final bottom = (viewport.height - now.y) / k + camera.y;
    final mx = marginPx.dx / renderRatio;
    final my = marginPx.dy / renderRatio;
    return left >= -mx &&
        top >= -my &&
        right <= viewport.width + mx &&
        bottom <= viewport.height + my;
  }

  void paint(Canvas canvas, Camera now) {
    final k = now.scale / camera.scale;
    canvas
      ..save()
      ..translate(now.x - camera.x * k, now.y - camera.y * k)
      ..scale(k)
      ..translate(-marginPx.dx / renderRatio, -marginPx.dy / renderRatio)
      ..scale(1 / renderRatio)
      ..drawImage(
        image,
        Offset.zero,
        Paint()
          ..filterQuality = now == camera && isFull
              ? FilterQuality.none
              : FilterQuality.low,
      )
      ..restore();
  }

  void dispose() => image.dispose();
}
