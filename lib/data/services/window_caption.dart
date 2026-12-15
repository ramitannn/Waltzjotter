import 'package:flutter/services.dart';

/// Tints the Windows title bar to match the app's chrome, through the
/// native runner (`windows/runner/flutter_window.cpp`). Windows 10 keeps
/// a plain light or dark bar.
abstract final class WindowCaption {
  static const _channel = MethodChannel('waltzjotter/window');
  static (int, bool)? _last;

  /// Sets the bar to [argb] with light or [dark] buttons and title. Safe
  /// to call on every build: repeats are skipped.
  static Future<void> set(int argb, {required bool dark}) async {
    if (_last == (argb, dark)) return;
    _last = (argb, dark);
    try {
      await _channel.invokeMethod<void>('setCaption', {
        'color': argb,
        'dark': dark,
      });
    } on MissingPluginException {
      // Tests and non-Windows hosts have no runner to answer.
    }
  }
}
