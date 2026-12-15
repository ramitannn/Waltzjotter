import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';

/// Bottom-left zoom readout. Tap for zoom in, out, 100% and show all.
class ZoomIndicator extends StatelessWidget {
  const ZoomIndicator({
    required this.camera,
    required this.onReset,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onShowAll,
    super.key,
  });

  final ValueListenable<Camera> camera;
  final VoidCallback onReset;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    return ValueListenableBuilder<Camera>(
      valueListenable: camera,
      builder: (context, cam, _) => Material(
        color: chrome.surface,
        shape: StadiumBorder(side: BorderSide(color: chrome.border)),
        elevation: 2,
        shadowColor: const Color(0x33000000),
        child: PopupMenuButton<VoidCallback>(
          tooltip: 'Zoom',
          onSelected: (action) => action(),
          itemBuilder: (context) => [
            PopupMenuItem(value: onZoomIn, child: const Text('Zoom in')),
            PopupMenuItem(value: onZoomOut, child: const Text('Zoom out')),
            PopupMenuItem(value: onReset, child: const Text('Zoom to 100%')),
            PopupMenuItem(
              value: onShowAll,
              child: const Text('Show everything'),
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              '${(cam.scale * 100).round()}%',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: chrome.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
