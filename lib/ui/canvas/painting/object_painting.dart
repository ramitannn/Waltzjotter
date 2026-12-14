import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/ui/canvas/painting/canvas_images.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// Sticky note text: size and inset, in page units.
const double kStickyFontSize = 20;
const double kStickyPadding = 16;

/// Draws any object in page coordinates; see [paintStroke] for [map] and
/// [dark].
void paintObject(
  Canvas canvas,
  CanvasObject o,
  PageMap map, {
  bool dark = false,
}) {
  switch (o) {
    case final Stroke s:
      paintStroke(canvas, s, map, dark: dark);
    case final BoxedObject b:
      canvas
        ..save()
        ..translate(b.box.centreX, b.box.centreY)
        ..rotate(b.box.rotation)
        ..translate(-b.box.width / 2, -b.box.height / 2);
      _paintBoxed(canvas, b, dark);
      canvas.restore();
  }
}

/// Paints [b] in its own frame: origin at its top-left corner, unrotated.
void _paintBoxed(Canvas canvas, BoxedObject b, bool dark) {
  final size = Size(b.box.width, b.box.height);
  final rect = Offset.zero & size;
  switch (b) {
    case final TextBlock t:
      final text = textLayout(t, dark: dark);
      text.paint(canvas, Offset.zero);
      text.dispose();
    case final StickyNote n:
      final paper = Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)));
      canvas
        ..drawShadow(paper, Colors.black, 6, false)
        ..drawPath(paper, Paint()..color = Color(n.color))
        ..save()
        ..clipRect(rect);
      final text = stickyLayout(n);
      text.paint(canvas, const Offset(kStickyPadding, kStickyPadding));
      text.dispose();
      canvas.restore();
    case final ShapeObj s:
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = inkColor(s.strokeColor, dark: dark);
      final fill = s.fillColor;
      switch (s.kind) {
        case ShapeKind.rectangle:
          if (fill != null) {
            canvas.drawRect(rect, Paint()..color = inkColor(fill, dark: dark));
          }
          canvas.drawRect(rect, line);
        case ShapeKind.ellipse:
          if (fill != null) {
            canvas.drawOval(rect, Paint()..color = inkColor(fill, dark: dark));
          }
          canvas.drawOval(rect, line);
        case ShapeKind.line || ShapeKind.arrow:
          final y = size.height / 2;
          final end = Offset(size.width, y);
          canvas.drawLine(Offset(0, y), end, line);
          if (s.kind == ShapeKind.arrow) {
            final head = math.min(size.width / 3, 10 + s.strokeWidth * 3);
            canvas
              ..drawLine(end, end + Offset(-head, -head * 0.6), line)
              ..drawLine(end, end + Offset(-head, head * 0.6), line);
          }
      }
    case final ImageObj i:
      final image = CanvasImages.get(i.imageId);
      if (image == null) {
        canvas.drawRect(rect, Paint()..color = const Color(0x14000000));
      } else {
        canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          rect,
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
  }
}

TextStyle textStyle(TextBlock t, {bool dark = false}) => TextStyle(
  color: inkColor(t.color, dark: dark),
  fontSize: t.fontSize,
  height: 1.3,
);

TextStyle stickyStyle() => const TextStyle(
  color: AppColors.ink,
  fontSize: kStickyFontSize,
  height: 1.3,
);

/// [t]'s text laid out to its box width. Dispose after use.
///
/// shortcut: laid out on every paint; cache per object if pages with many
/// text blocks make raster retakes slow.
TextPainter textLayout(TextBlock t, {bool dark = false}) => TextPainter(
  text: TextSpan(
    text: t.text,
    style: textStyle(t, dark: dark),
  ),
  textDirection: TextDirection.ltr,
)..layout(minWidth: t.box.width, maxWidth: t.box.width);

TextPainter stickyLayout(StickyNote n) => TextPainter(
  text: TextSpan(text: n.text, style: stickyStyle()),
  textDirection: TextDirection.ltr,
)..layout(maxWidth: math.max(0, n.box.width - kStickyPadding * 2));

/// [t] with its box as tall as its laid-out text, so bounds and hit tests
/// match what is drawn.
TextBlock fitText(TextBlock t) {
  final layout = textLayout(t);
  final h = math.max(layout.height, t.fontSize * 1.3);
  layout.dispose();
  return t.withBox(t.box.withHeight(h));
}

/// The frame of an object: its box, or its bounds for a stroke.
Box frameOf(CanvasObject o) => switch (o) {
  BoxedObject(:final box) => box,
  Stroke(:final bounds) => Box(
    x: bounds.left,
    y: bounds.top,
    width: bounds.width,
    height: bounds.height,
  ),
};
