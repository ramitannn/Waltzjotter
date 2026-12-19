import 'package:material_ui/material_ui.dart';

/// Chrome colours that follow light or dark mode, taken from the brand
/// wordmark: warm grid paper, ink-black text, a highlighter [highlight]
/// for the main action and selection, and the blue pen as [accent] for
/// focus and links. A sidebar [rail] sits a step darker than the [page];
/// floating [surface]s (bars, palette, cards, menus) carry a hairline
/// [border].
@immutable
class AppChrome extends ThemeExtension<AppChrome> {
  const AppChrome({
    required this.rail,
    required this.page,
    required this.surface,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.highlight,
  });

  static const light = AppChrome(
    rail: Color(0xFFF0EEE6),
    page: Color(0xFFF8F7F2),
    surface: Color(0xFFFFFEFA),
    border: Color(0xFFE5E2D7),
    text: Color(0xFF1C1C1E),
    muted: Color(0xFF6B6961),
    faint: Color(0xFF8E8B81),
    accent: Color(0xFF0A6FD6),
    highlight: Color(0xFFF9D84A),
  );

  static const dark = AppChrome(
    rail: Color(0xFF1A1918),
    page: Color(0xFF201F1D),
    surface: Color(0xFF2C2B28),
    border: Color(0xFF3A3834),
    text: Color(0xFFEDEBE4),
    muted: Color(0xFFA09D94),
    faint: Color(0xFF7A776F),
    accent: Color(0xFF3D9BFF),
    highlight: Color(0xFFF9D84A),
  );

  /// Sidebar and title bar.
  final Color rail;

  /// Behind the library's page grid and lists.
  final Color page;

  /// Floating chrome: bars, palette, cards, menus, dialogs.
  final Color surface;

  /// The quiet hairline around [surface]s and between panes.
  final Color border;
  final Color text;

  /// Secondary text and idle icons.
  final Color muted;

  /// Dates, hints, counts.
  final Color faint;
  final Color accent;

  /// Highlighter yellow: the main button and selected rows. Text on it is
  /// always ink black ([onHighlight]), in both modes.
  final Color highlight;
  static const onHighlight = Color(0xFF1C1C1E);

  bool get _isDark => text.computeLuminance() > 0.5;

  /// Background washes: black on light, white on dark.
  Color get hover =>
      _isDark ? const Color(0x0FFFFFFF) : const Color(0x0D000000);
  Color get selected =>
      _isDark ? const Color(0x1AFFFFFF) : const Color(0x14000000);

  /// A highlighter stroke behind the selected row or segment.
  Color get marked => highlight.withValues(alpha: _isDark ? 0.2 : 0.45);

  static AppChrome of(BuildContext context) =>
      Theme.of(context).extension<AppChrome>() ?? light;

  @override
  AppChrome copyWith({
    Color? rail,
    Color? page,
    Color? surface,
    Color? border,
    Color? text,
    Color? muted,
    Color? faint,
    Color? accent,
    Color? highlight,
  }) => AppChrome(
    rail: rail ?? this.rail,
    page: page ?? this.page,
    surface: surface ?? this.surface,
    border: border ?? this.border,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    faint: faint ?? this.faint,
    accent: accent ?? this.accent,
    highlight: highlight ?? this.highlight,
  );

  @override
  AppChrome lerp(AppChrome? other, double t) => other == null
      ? this
      : AppChrome(
          rail: Color.lerp(rail, other.rail, t)!,
          page: Color.lerp(page, other.page, t)!,
          surface: Color.lerp(surface, other.surface, t)!,
          border: Color.lerp(border, other.border, t)!,
          text: Color.lerp(text, other.text, t)!,
          muted: Color.lerp(muted, other.muted, t)!,
          faint: Color.lerp(faint, other.faint, t)!,
          accent: Color.lerp(accent, other.accent, t)!,
          highlight: Color.lerp(highlight, other.highlight, t)!,
        );
}
