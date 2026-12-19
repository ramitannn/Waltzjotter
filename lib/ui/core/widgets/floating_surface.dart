import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';

/// Floating chrome over the canvas (bars, badges, the palette), as macOS
/// draws it: the chrome surface, a hairline and one soft shadow, never
/// Material elevation. Buttons inside keep their hover and press shading.
class FloatingSurface extends StatelessWidget {
  const FloatingSurface({
    required this.child,
    this.shape = const StadiumBorder(),
    super.key,
  });

  final Widget child;
  final OutlinedBorder shape;

  @override
  Widget build(BuildContext context) {
    final c = AppChrome.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: shape.copyWith(side: BorderSide(color: c.border)),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}
