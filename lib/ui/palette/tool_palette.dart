import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// Freeform-style floating palette: tools, colours and thickness.
class ToolPalette extends StatelessWidget {
  const ToolPalette({
    required this.settings,
    required this.onChanged,
    super.key,
  });

  final ToolSettings settings;
  final ValueChanged<ToolSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final range = kThicknessRange[settings.tool]!;
    // Scales down on short windows instead of overflowing.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.chrome,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: AppColors.chromeBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tool in InkTool.values)
                _ToolButton(
                  tool: tool,
                  color: settings.color,
                  selected: settings.tool == tool,
                  onTap: () => onChanged(settings.withTool(tool)),
                ),
              const _Divider(),
              for (final c in kInkColors)
                _Swatch(
                  color: c,
                  selected: settings.color == c,
                  onTap: () => onChanged(settings.withColor(c)),
                ),
              if (settings.tool.hasThickness) ...[
                const _Divider(),
                _ThicknessPreview(settings: settings),
                const SizedBox(height: 4),
                SizedBox(
                  height: 110,
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: AppColors.ink,
                        inactiveTrackColor: const Color(0x22000000),
                        thumbColor: AppColors.chrome,
                        overlayShape: SliderComponentShape.noOverlay,
                      ),
                      child: Slider(
                        value: settings.currentThickness,
                        min: range.min,
                        max: range.max,
                        onChanged: (v) => onChanged(settings.withThickness(v)),
                      ),
                    ),
                  ),
                ),
                Text(
                  settings.currentThickness.round().toString(),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8E8E93),
                  ),
                ),
              ],
              if (settings.tool == InkTool.eraser) ...[
                const _Divider(),
                for (final mode in EraserMode.values)
                  _EraserModeButton(
                    mode: mode,
                    selected: settings.eraserMode == mode,
                    onTap: () => onChanged(settings.withEraserMode(mode)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 1,
    margin: const EdgeInsets.symmetric(vertical: 10),
    color: const Color(0x1A000000),
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final InkTool tool;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: switch (tool) {
        InkTool.pen => 'Pen',
        InkTool.pencil => 'Pencil',
        InkTool.eraser => 'Eraser',
        InkTool.lasso => 'Lasso: select, move, delete',
      },
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedSlide(
          // Selected tool slides out towards the canvas, like Freeform.
          offset: Offset(selected ? -0.18 : 0, 0),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: SizedBox(
            width: 44,
            height: 50,
            child: CustomPaint(painter: _NibPainter(tool, color)),
          ),
        ),
      ),
    );
  }
}

/// Draws a small Freeform-like tool: a body with a coloured tip, seen from
/// the side, pointing left towards the canvas.
class _NibPainter extends CustomPainter {
  _NibPainter(this.tool, this.color);

  final InkTool tool;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final w = size.width;
    final cy = h / 2;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x33000000);

    switch (tool) {
      case InkTool.lasso:
        // A dashed loop with a tail, like a lasso rope.
        final loop = Rect.fromCenter(
          center: Offset(w / 2 + 2, cy - 3),
          width: 26,
          height: 18,
        );
        final rope = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF3A3A3C);
        const segments = 12;
        for (var k = 0; k < segments; k += 2) {
          canvas.drawArc(
            loop,
            k * 2 * math.pi / segments,
            2 * math.pi / segments,
            false,
            rope,
          );
        }
        canvas.drawPath(
          Path()
            ..moveTo(loop.left + 6, loop.bottom - 2)
            ..quadraticBezierTo(loop.left, cy + 12, loop.left + 8, cy + 16),
          rope,
        );
      case InkTool.eraser:
        final body = RRect.fromLTRBR(
          6,
          cy - 11,
          w - 2,
          cy + 11,
          const Radius.circular(6),
        );
        canvas.drawRRect(body, Paint()..color = const Color(0xFFFFB3C7));
        final band = RRect.fromLTRBR(
          w - 16,
          cy - 11,
          w - 2,
          cy + 11,
          const Radius.circular(6),
        );
        canvas.drawRRect(band, Paint()..color = const Color(0xFFE5E5EA));
        canvas.drawRRect(body, outline);
      case InkTool.pen:
      case InkTool.pencil:
        final pencil = tool == InkTool.pencil;
        final bodyColor = pencil
            ? const Color(0xFFFFD60A)
            : const Color(0xFFF2F2F7);
        final body = RRect.fromLTRBR(
          18,
          cy - 8,
          w - 2,
          cy + 8,
          const Radius.circular(4),
        );
        canvas.drawRRect(body, Paint()..color = bodyColor);
        canvas.drawRRect(body, outline);
        // Cone towards the tip.
        final cone = Path()
          ..moveTo(18, cy - 8)
          ..lineTo(6, cy - 2)
          ..lineTo(6, cy + 2)
          ..lineTo(18, cy + 8)
          ..close();
        canvas.drawPath(
          cone,
          Paint()
            ..color = pencil
                ? const Color(0xFFE8C9A0)
                : const Color(0xFFF2F2F7),
        );
        canvas.drawPath(cone, outline);
        // Tip in the current ink colour.
        final tip = Path()
          ..moveTo(6, cy - 2)
          ..lineTo(1, cy)
          ..lineTo(6, cy + 2)
          ..close();
        canvas.drawPath(tip, Paint()..color = color);
        // Colour band on the body, as on Freeform's tools.
        canvas.drawRect(
          Rect.fromLTRB(24, cy - 8, 30, cy + 8),
          Paint()..color = color,
        );
    }
  }

  @override
  bool shouldRepaint(_NibPainter old) => old.tool != tool || old.color != color;
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 2,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _EraserModeButton extends StatelessWidget {
  const _EraserModeButton({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final EraserMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, tip) = switch (mode) {
      EraserMode.stroke => ('Stroke', 'Erase whole strokes'),
      EraserMode.partial => ('Part', 'Erase only what you touch'),
    };
    return Tooltip(
      message: tip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.chrome : const Color(0xFF8E8E93),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThicknessPreview extends StatelessWidget {
  const _ThicknessPreview({required this.settings});

  final ToolSettings settings;

  @override
  Widget build(BuildContext context) {
    final isEraser = settings.tool == InkTool.eraser;
    // Eraser thickness can be large; scale the preview to fit.
    final d = isEraser
        ? (settings.currentThickness / 80 * 30).clamp(6.0, 30.0)
        : settings.currentThickness.clamp(2.0, 30.0);
    return SizedBox(
      width: 34,
      height: 34,
      child: Center(
        child: Container(
          width: d,
          height: d,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isEraser ? null : settings.color,
            border: isEraser
                ? Border.all(color: const Color(0xFF8E8E93), width: 1.5)
                : null,
          ),
        ),
      ),
    );
  }
}
