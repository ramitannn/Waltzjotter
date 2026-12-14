import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// Chrome colours that follow light or dark mode: page paper, floating
/// surfaces (bars, palette, sidebar), their border, and text on them.
@immutable
class AppChrome extends ThemeExtension<AppChrome> {
  const AppChrome({
    required this.paper,
    required this.surface,
    required this.border,
    required this.text,
  });

  static const light = AppChrome(
    paper: AppColors.canvas,
    surface: AppColors.chrome,
    border: AppColors.chromeBorder,
    text: AppColors.ink,
  );

  static const dark = AppChrome(
    paper: AppColors.darkCanvas,
    surface: Color(0xFF2C2C2E),
    border: Color(0x24FFFFFF),
    text: Color(0xFFF2F2F7),
  );

  final Color paper;
  final Color surface;
  final Color border;
  final Color text;

  static AppChrome of(BuildContext context) =>
      Theme.of(context).extension<AppChrome>() ?? light;

  @override
  AppChrome copyWith({
    Color? paper,
    Color? surface,
    Color? border,
    Color? text,
  }) => AppChrome(
    paper: paper ?? this.paper,
    surface: surface ?? this.surface,
    border: border ?? this.border,
    text: text ?? this.text,
  );

  @override
  AppChrome lerp(AppChrome? other, double t) => other == null
      ? this
      : AppChrome(
          paper: Color.lerp(paper, other.paper, t)!,
          surface: Color.lerp(surface, other.surface, t)!,
          border: Color.lerp(border, other.border, t)!,
          text: Color.lerp(text, other.text, t)!,
        );
}
