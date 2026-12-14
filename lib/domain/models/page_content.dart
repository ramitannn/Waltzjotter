import 'package:waltzjotter/domain/models/canvas_object.dart';

/// Everything on one page, bottom to top. Not called `Page`: that clashes
/// with Flutter's navigator `Page` in every UI file.
///
/// Page metadata (title, section, order) lives in storage (step 5); this
/// is the content blob.
final class PageContent {
  PageContent([List<CanvasObject>? objects]) : objects = objects ?? [];

  /// Bottom to top. Change it through commands so undo stays exact.
  final List<CanvasObject> objects;

  Iterable<Stroke> get strokes => objects.whereType<Stroke>();

  /// Typed text on the page (text blocks and sticky notes), one object per
  /// line, for search. Handwriting is not included.
  String get searchText => [
    for (final o in objects)
      if (o case TextBlock(:final text) || StickyNote(:final text))
        if (text.trim().isNotEmpty) text.trim(),
  ].join('\n');
}
