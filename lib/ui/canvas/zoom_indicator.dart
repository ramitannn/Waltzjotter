import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/camera.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';

/// Bottom-left zoom readout. Tap to return to 100%.
class ZoomIndicator extends StatelessWidget {
  const ZoomIndicator({required this.camera, required this.onReset, super.key});

  final ValueListenable<Camera> camera;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    return ValueListenableBuilder<Camera>(
      valueListenable: camera,
      builder: (context, cam, _) => Tooltip(
        message: 'Reset to 100%',
        child: Material(
          color: chrome.surface,
          shape: StadiumBorder(side: BorderSide(color: chrome.border)),
          elevation: 2,
          shadowColor: const Color(0x33000000),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onReset,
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
      ),
    );
  }
}
