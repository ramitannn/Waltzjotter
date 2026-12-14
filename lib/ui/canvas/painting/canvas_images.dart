import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Decoded pictures for `ImageObj`s, by image id. Painting asks [get]; a
/// miss starts decoding through [loader] and bumps [decoded] when done,
/// so the raster can be retaken. Static like `BrushShaders`, because
/// painting is a free function.
abstract final class CanvasImages {
  /// Reads an image's bytes; set by the open page. Null means no images.
  static Uint8List? Function(String id)? loader;

  /// Bumped whenever an image finishes decoding.
  static final decoded = ValueNotifier<int>(0);

  static final Map<String, ui.Image> _images = {};
  static final Map<String, Future<void>> _pending = {};

  /// The decoded image, or null while it loads (or if it cannot).
  static ui.Image? get(String id) {
    final image = _images[id];
    if (image == null) unawaited(_decode(id));
    return image;
  }

  /// Decodes every id not yet loaded; for export, which cannot wait for a
  /// retake.
  static Future<void> ensure(Iterable<String> ids) =>
      Future.wait(ids.where((id) => !_images.containsKey(id)).map(_decode));

  /// Adds an image already decoded, e.g. one just inserted.
  static void put(String id, ui.Image image) {
    _images.remove(id)?.dispose();
    _images[id] = image;
  }

  /// Frees every image: call when the page closes.
  static void clear() {
    for (final i in _images.values) {
      i.dispose();
    }
    _images.clear();
    _pending.clear();
  }

  /// Decodes once per id. A failure is remembered, so a broken file is
  /// not retried on every paint.
  static Future<void> _decode(String id) => _pending[id] ??= () async {
    final bytes = loader?.call(id);
    if (bytes == null) return;
    try {
      final image = await decodeImage(bytes);
      if (_pending.containsKey(id)) {
        put(id, image);
        decoded.value++;
      } else {
        image.dispose(); // cleared while decoding
      }
    } on Exception {
      // Unreadable image: painted as a placeholder.
    }
  }();

  static Future<ui.Image> decodeImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}
