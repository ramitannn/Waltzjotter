import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/radii.dart';
import 'package:waltzjotter/ui/core/theme/text_size.dart';

/// Colour tokens for the Freeform-style look: soft paper canvas,
/// white floating chrome, pastel sticky notes.
abstract final class AppColors {
  static const Color canvas = Color(0xFFFAFAF7);

  /// Page paper in dark mode.
  static const Color darkCanvas = Color(0xFF1E1E20);
  static const Color chrome = Color(0xFFFFFFFF);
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

/// Material themes built from [AppChrome]: system sans, hairlines instead
/// of shadows, soft corners, no ripple. The highlighter marks the main
/// action and selection, as in the wordmark; the blue pen marks focus.
abstract final class AppTheme {
  static ThemeData light() => _theme(AppChrome.light, Brightness.light);

  static ThemeData dark() => _theme(AppChrome.dark, Brightness.dark);

  /// Segoe UI Variable on Windows 11, the nearest to Apple's SF; Segoe UI
  /// on Windows 10.
  static const fontFamily = 'Segoe UI Variable Text';
  static const fontFallback = ['Segoe UI'];

  static ThemeData _theme(AppChrome c, Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: c.accent,
          brightness: brightness,
        ).copyWith(
          primary: c.accent,
          onPrimary: Colors.white,
          surface: c.page,
          onSurface: c.text,
          onSurfaceVariant: c.muted,
          outline: c.border,
          outlineVariant: c.border,
          // Material tints raised surfaces with the accent; keep them neutral.
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: c.surface,
          surfaceContainerLow: c.surface,
          surfaceContainer: c.surface,
          surfaceContainerHigh: c.surface,
          surfaceContainerHighest: c.rail,
        );
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
    );
    // A component's textStyle replaces the text theme, so start from the
    // font each time.
    TextStyle ui({
      double size = TextSize.ui,
      FontWeight? weight,
      Color? color,
    }) => TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );
    final radius = BorderRadius.circular(Radii.medium);
    final hairline = BorderSide(color: c.border);
    final text = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);

    return base.copyWith(
      // Plain clicks: no ripple circle spreading from buttons.
      splashFactory: NoSplash.splashFactory,
      // A short fade, as macOS swaps views, instead of Windows' zoom.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.windows: _FadeTransitions()},
      ),
      scaffoldBackgroundColor: c.page,
      canvasColor: c.page,
      dividerColor: c.border,
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      hoverColor: c.hover,
      textTheme: text.copyWith(
        headlineSmall: ui(
          size: TextSize.title,
          weight: FontWeight.w700,
          color: c.text,
        ).copyWith(letterSpacing: -0.3, height: 1.2),
        titleMedium: ui(
          size: TextSize.lead,
          weight: FontWeight.w600,
          color: c.text,
        ),
        titleSmall: ui(weight: FontWeight.w600, color: c.muted),
        labelLarge: ui(
          size: TextSize.meta,
          weight: FontWeight.w600,
          color: c.muted,
        ),
        bodyLarge: ui(size: TextSize.large, color: c.text),
        bodyMedium: ui(color: c.text),
        bodySmall: ui(size: TextSize.meta, color: c.faint),
      ),
      iconTheme: IconThemeData(color: c.muted, size: 20),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.highlight.withValues(alpha: 0.5),
      ),
      // Fields: a soft wash; the accent marks only the one in use.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        isDense: true,
        hintStyle: ui(color: c.faint),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: hairline,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: c.accent),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        textStyle: ui(size: TextSize.meta, color: c.text),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.small),
          border: Border.all(color: c.border),
        ),
      ),
      // One solid button per screen at most: a highlighter swipe with ink
      // on it, like the app icon.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.highlight,
          foregroundColor: AppChrome.onHighlight,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: ui(weight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          side: hairline,
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: ui(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: ui(weight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: c.muted,
          hoverColor: c.hover,
          highlightColor: c.selected,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          foregroundColor: c.text,
          selectedForegroundColor: c.text,
          selectedBackgroundColor: c.marked,
          side: hairline,
          textStyle: ui(),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.muted,
        textColor: c.text,
        selectedColor: c.text,
        selectedTileColor: c.marked,
        shape: RoundedRectangleBorder(borderRadius: radius),
        titleTextStyle: ui(color: c.text),
        subtitleTextStyle: ui(size: TextSize.meta, color: c.faint),
        dense: true,
        horizontalTitleGap: 10,
        minLeadingWidth: 20,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          side: hairline,
        ),
      ),
      // Dialogs: a sheet of paper with a hairline.
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          side: hairline,
        ),
        titleTextStyle: ui(
          size: TextSize.lead,
          weight: FontWeight.w600,
          color: c.text,
        ),
        contentTextStyle: ui(color: c.muted),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: Colors.black.withValues(
          alpha: brightness == Brightness.dark ? 0.6 : 0.25,
        ),
        shape: RoundedRectangleBorder(borderRadius: radius, side: hairline),
        textStyle: ui(color: c.text),
        labelTextStyle: WidgetStatePropertyAll(ui(color: c.text)),
        menuPadding: const EdgeInsets.symmetric(vertical: 4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.text,
        contentTextStyle: ui(color: c.page),
        shape: RoundedRectangleBorder(borderRadius: radius),
        elevation: 2,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.border,
        thumbColor: c.surface,
      ),
      // Thin and quiet until the pointer is near.
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged)
              ? c.faint
              : c.border,
        ),
        thickness: const WidgetStatePropertyAll(5),
        radius: const Radius.circular(Radii.small),
      ),
      extensions: [c],
    );
  }
}

/// Pages fade in over the one below, quickly.
class _FadeTransitions extends PageTransitionsBuilder {
  const _FadeTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );
}
