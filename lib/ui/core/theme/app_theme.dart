import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';

/// Colour tokens for the Freeform-style look: soft paper canvas,
/// white floating chrome, pastel sticky notes.
abstract final class AppColors {
  static const Color canvas = Color(0xFFFAFAF7);

  /// Page paper in dark mode.
  static const Color darkCanvas = Color(0xFF1E1E20);
  static const Color chrome = Color(0xFFFFFFFF);
  static const Color chromeBorder = Color(0x14000000);
  static const Color ink = Color(0xFF1C1C1E);
  static const Color accent = Color(0xFF0A84FF);

  static const List<Color> stickyNotes = [
    Color(0xFFFFE680),
    Color(0xFFFFB3D9),
    Color(0xFFB8E6B8),
    Color(0xFFB3D9FF),
    Color(0xFFE0C3FC),
  ];
}

abstract final class AppTheme {
  static ThemeData light() => _theme(AppChrome.light, Brightness.light);

  static ThemeData dark() => _theme(AppChrome.dark, Brightness.dark);

  static ThemeData _theme(AppChrome chrome, Brightness brightness) {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: brightness,
        surface: chrome.paper,
      ),
      scaffoldBackgroundColor: chrome.paper,
      // Plain clicks: no ripple circle spreading from buttons.
      splashFactory: NoSplash.splashFactory,
      extensions: [chrome],
    );
  }
}
