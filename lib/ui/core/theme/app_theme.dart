import 'package:material_ui/material_ui.dart';

/// Colour tokens for the Freeform-style look: soft paper canvas,
/// white floating chrome, pastel sticky notes.
abstract final class AppColors {
  static const Color canvas = Color(0xFFFAFAF7);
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
  static ThemeData light() {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        surface: AppColors.canvas,
      ),
      scaffoldBackgroundColor: AppColors.canvas,
      // Plain clicks: no ripple circle spreading from buttons.
      splashFactory: NoSplash.splashFactory,
    );
  }
}
