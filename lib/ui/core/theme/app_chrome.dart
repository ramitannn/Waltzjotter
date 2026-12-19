import 'package:material_ui/material_ui.dart';

/// Chrome colours that follow light or dark mode, in the manner of macOS
/// (taken from Marksource's Paper and Ink themes): a sidebar [rail] a step
/// darker than the [page], white floating [surface]s (bars, palette,
/// cards, menus) with a hairline [border], text in three strengths and
/// one [accent] for selection, focus and the main action.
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
  });

  static const light = AppChrome(
    rail: Color(0xFFEBEBED),
    page: Color(0xFFF5F5F7),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE3E3E8),
    text: Color(0xFF1D1D1F),
    muted: Color(0xFF6E6E73),
    faint: Color(0xFF86868B),
    accent: Color(0xFF0071E3),
  );

  static const dark = AppChrome(
    rail: Color(0xFF19191B),
    page: Color(0xFF1E1E20),
    surface: Color(0xFF2A2B2F),
    border: Color(0xFF35373C),
    text: Color(0xFFE8E8E6),
    muted: Color(0xFF9A9B9F),
    faint: Color(0xFF75767B),
    accent: Color(0xFF0A84FF),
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

  bool get _isDark => text.computeLuminance() > 0.5;

  /// Background washes: black on light, white on dark.
  Color get hover =>
      _isDark ? const Color(0x0FFFFFFF) : const Color(0x0D000000);
  Color get selected =>
      _isDark ? const Color(0x1AFFFFFF) : const Color(0x14000000);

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
  }) => AppChrome(
    rail: rail ?? this.rail,
    page: page ?? this.page,
    surface: surface ?? this.surface,
    border: border ?? this.border,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    faint: faint ?? this.faint,
    accent: accent ?? this.accent,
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
        );
}
