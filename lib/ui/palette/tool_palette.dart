import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/painting/stroke_painting.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';

/// Freeform-style floating palette: grip, undo and redo, tools, colours
/// and thickness.
///
/// Docks to either side of the window; tools point towards the canvas.
/// Dragging is reported through [onDragUpdate] and [onDragEnd] so the
/// owner decides where it docks.
class ToolPalette extends StatelessWidget {
  const ToolPalette({
    required this.settings,
    required this.onChanged,
    required this.history,
    required this.onUndo,
    required this.onRedo,
    required this.onPickColor,
    required this.onDragUpdate,
    required this.onDragEnd,
    this.dockedLeft = false,
    this.pickerOpen = false,
    super.key,
  });

  final ToolSettings settings;
  final ValueChanged<ToolSettings> onChanged;
  final ValueListenable<({bool undo, bool redo})> history;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  /// Opens or closes the custom colour picker.
  final VoidCallback onPickColor;

  /// Drag delta in logical pixels.
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;

  final bool dockedLeft;
  final bool pickerOpen;

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    final tool = settings.tool;
    final range = kThicknessRange[tool]!;
    final color = settings.color;
    final custom = tool.draws && !kInkColors.contains(color);
    // Scales down on short windows instead of overflowing.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: chrome.surface,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: chrome.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: Theme.of(context).brightness == Brightness.dark
                    ? 0.35
                    : 0.08,
              ),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Grip(onDragUpdate: onDragUpdate, onDragEnd: onDragEnd),
              ValueListenableBuilder(
                valueListenable: history,
                builder: (context, h, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SmallIconButton(
                      icon: Icons.undo,
                      tooltip: 'Undo (Ctrl+Z)',
                      onPressed: h.undo ? onUndo : null,
                    ),
                    _SmallIconButton(
                      icon: Icons.redo,
                      tooltip: 'Redo (Ctrl+Y)',
                      onPressed: h.redo ? onRedo : null,
                    ),
                  ],
                ),
              ),
              const _Divider(),
              for (final t in InkTool.values) ...[
                // Drawing tools above, eraser and lasso below.
                if (t == InkTool.eraser) const _Divider(),
                _ToolButton(
                  tool: t,
                  color: settings.colorOf(t),
                  selected: tool == t,
                  pointsRight: dockedLeft,
                  onTap: () => onChanged(settings.withTool(t)),
                ),
              ],
              if (tool.draws) ...[
                const _Divider(),
                SizedBox(
                  width: 64,
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      for (final c in kInkColors)
                        _Swatch(
                          color: c,
                          selected: color == c,
                          onTap: () => onChanged(settings.withColor(c)),
                        ),
                    ],
                  ),
                ),
                _CustomColorButton(
                  color: custom ? color : null,
                  open: pickerOpen,
                  onTap: onPickColor,
                ),
              ],
              if (tool.hasThickness) ...[
                const _Divider(),
                _ThicknessPreview(settings: settings),
                _SizePresets(
                  range: range,
                  value: settings.currentThickness,
                  onPick: (v) => onChanged(settings.withThickness(v)),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 84,
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: chrome.text,
                        inactiveTrackColor: const Color(0x22000000),
                        thumbColor: chrome.surface,
                        overlayShape: SliderComponentShape.noOverlay,
                      ),
                      // Slider and the grip each own an OverlayPortal
                      // (value indicator, tooltip). Without their own
                      // semantics nodes both merge into one ancestor node
                      // that keeps only one portal link, the other overlay
                      // node is orphaned, and the Windows engine's
                      // accessibility bridge crashes (flutter_windows.dll,
                      // CreateRemoveReparentedNodesUpdate). Guarded by
                      // test/ui/semantics_tree_test.dart.
                      child: Semantics(
                        container: true,
                        child: Slider(
                          value: settings.currentThickness,
                          min: range.min,
                          max: range.max,
                          onChanged: (v) =>
                              onChanged(settings.withThickness(v)),
                        ),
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
              if (tool == InkTool.eraser) ...[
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

/// Handle at the top of the palette for dragging it to the other side.
class _Grip extends StatelessWidget {
  const _Grip({required this.onDragUpdate, required this.onDragEnd});

  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;

  // Own semantics node: see the note on the slider in ToolPalette.
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Tooltip(
      message: 'Drag to move the palette',
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => onDragUpdate(d.delta),
          onPanEnd: (_) => onDragEnd(),
          onPanCancel: onDragEnd,
          child: SizedBox(
            width: 56,
            height: 22,
            child: Center(
              child: Container(
                width: 28,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0x33000000),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SmallIconButton extends StatelessWidget {
  const _SmallIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    icon: Icon(icon, size: 20),
    onPressed: onPressed,
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 30, height: 34),
  );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 1,
    margin: const EdgeInsets.symmetric(vertical: 8),
    color: const Color(0x1A000000),
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.color,
    required this.selected,
    required this.pointsRight,
    required this.onTap,
  });

  final InkTool tool;
  final Color color;
  final bool selected;
  final bool pointsRight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final nib = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 52,
      height: 40,
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: selected ? accent.withValues(alpha: 0.12) : null,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected ? accent.withValues(alpha: 0.45) : Colors.transparent,
        ),
      ),
      child: CustomPaint(painter: _NibPainter(tool, color)),
    );
    return Tooltip(
      message:
          '${switch (tool) {
            InkTool.pen => 'Pen',
            InkTool.marker => 'Marker',
            InkTool.highlighter => 'Highlighter',
            InkTool.pencil => 'Pencil',
            InkTool.crayon => 'Crayon',
            InkTool.eraser => 'Eraser',
            InkTool.lasso => 'Lasso: select, move, delete',
          }} (${tool.shortcut.toUpperCase()})',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedSlide(
          // Selected tool slides out towards the canvas, like Freeform.
          offset: Offset(selected ? (pointsRight ? 0.18 : -0.18) : 0, 0),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: pointsRight ? Transform.flip(flipX: true, child: nib) : nib,
        ),
      ),
    );
  }
}

/// Draws a small Freeform-like tool seen from the side, tip pointing left
/// towards the canvas.
class _NibPainter extends CustomPainter {
  _NibPainter(this.tool, this.color);

  final InkTool tool;
  final Color color;

  static final _outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = const Color(0x33000000);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final cy = size.height / 2;
    final ink = Paint()..color = color;

    switch (tool) {
      case InkTool.lasso:
        _lasso(canvas, w, cy);
      case InkTool.eraser:
        final body = RRect.fromLTRBR(
          6,
          cy - 10,
          w - 2,
          cy + 10,
          const Radius.circular(6),
        );
        canvas
          ..drawRRect(body, Paint()..color = const Color(0xFFFFB3C7))
          ..drawRRect(
            RRect.fromLTRBR(
              w - 16,
              cy - 10,
              w - 2,
              cy + 10,
              const Radius.circular(6),
            ),
            Paint()..color = const Color(0xFFE5E5EA),
          )
          ..drawRRect(body, _outline);
      case InkTool.pen:
      case InkTool.pencil:
        final pencil = tool == InkTool.pencil;
        final body = RRect.fromLTRBR(
          18,
          cy - 7,
          w - 2,
          cy + 7,
          const Radius.circular(4),
        );
        canvas
          ..drawRRect(
            body,
            Paint()
              ..color = pencil
                  ? const Color(0xFFFFD60A)
                  : const Color(0xFFF2F2F7),
          )
          ..drawRRect(body, _outline);
        final cone = Path()
          ..moveTo(18, cy - 7)
          ..lineTo(6, cy - 2)
          ..lineTo(6, cy + 2)
          ..lineTo(18, cy + 7)
          ..close();
        canvas
          ..drawPath(
            cone,
            Paint()
              ..color = pencil
                  ? const Color(0xFFE8C9A0)
                  : const Color(0xFFF2F2F7),
          )
          ..drawPath(cone, _outline)
          ..drawPath(
            Path()
              ..moveTo(6, cy - 2)
              ..lineTo(1, cy)
              ..lineTo(6, cy + 2)
              ..close(),
            ink,
          )
          // Colour band on the body, as on Freeform's tools.
          ..drawRect(Rect.fromLTRB(24, cy - 7, 30, cy + 7), ink);
      case InkTool.marker:
        // Fat barrel, collar and a blunt felt tip.
        final body = RRect.fromLTRBR(
          16,
          cy - 9,
          w - 2,
          cy + 9,
          const Radius.circular(5),
        );
        canvas
          ..drawRRect(body, Paint()..color = const Color(0xFFF2F2F7))
          ..drawRRect(body, _outline)
          ..drawRect(Rect.fromLTRB(w - 14, cy - 9, w - 2, cy + 9), ink)
          ..drawRect(
            Rect.fromLTRB(10, cy - 6, 16, cy + 6),
            Paint()..color = const Color(0xFFD1D1D6),
          )
          ..drawRRect(
            RRect.fromLTRBR(3, cy - 4, 10, cy + 4, const Radius.circular(3)),
            ink,
          );
      case InkTool.highlighter:
        // Wide flat body with a slanted chisel tip.
        final body = RRect.fromLTRBR(
          16,
          cy - 10,
          w - 2,
          cy + 10,
          const Radius.circular(4),
        );
        canvas
          ..drawRRect(body, Paint()..color = color.withValues(alpha: 0.55))
          ..drawRRect(body, _outline)
          ..drawPath(
            Path()
              ..moveTo(16, cy - 7)
              ..lineTo(4, cy - 2)
              ..lineTo(8, cy + 7)
              ..lineTo(16, cy + 7)
              ..close(),
            ink,
          );
      case InkTool.crayon:
        // Wax stick in its colour, a paper wrapper and a worn cone.
        final stick = RRect.fromLTRBR(
          14,
          cy - 7,
          w - 2,
          cy + 7,
          const Radius.circular(3),
        );
        canvas
          ..drawRRect(stick, ink)
          ..drawRect(
            Rect.fromLTRB(22, cy - 7, w - 8, cy + 7),
            Paint()..color = const Color(0xFFF7F3E8),
          )
          ..drawRect(Rect.fromLTRB(26, cy - 7, 29, cy + 7), ink)
          ..drawRect(Rect.fromLTRB(w - 14, cy - 7, w - 11, cy + 7), ink)
          ..drawRRect(stick, _outline)
          ..drawPath(
            Path()
              ..moveTo(14, cy - 7)
              ..quadraticBezierTo(5, cy - 3, 3, cy)
              ..quadraticBezierTo(5, cy + 3, 14, cy + 7)
              ..close(),
            ink,
          );
    }
  }

  static void _lasso(Canvas canvas, double w, double cy) {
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
    // As the ink shows on the page: black is white on dark paper.
    final shown = inkColor(
      color.toARGB32(),
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? shown : Colors.transparent,
            width: 2,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(color: shown, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// Opens the colour picker. A rainbow ring; filled with the current colour
/// when it is not one of the swatches.
class _CustomColorButton extends StatelessWidget {
  const _CustomColorButton({
    required this.color,
    required this.open,
    required this.onTap,
  });

  final Color? color;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    return Tooltip(
      message: 'Custom colour',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: [
                Color(0xFFFF3B30),
                Color(0xFFFFD60A),
                Color(0xFF34C759),
                Color(0xFF0A84FF),
                Color(0xFFAF52DE),
                Color(0xFFFF3B30),
              ],
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color ?? chrome.surface,
              border: Border.all(color: chrome.surface, width: 2),
            ),
            child: color == null
                ? Icon(
                    open ? Icons.close : Icons.add,
                    size: 14,
                    color: const Color(0xFF8E8E93),
                  )
                : null,
          ),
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
    final chrome = AppChrome.of(context);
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
            color: selected ? chrome.text : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? chrome.surface : const Color(0xFF8E8E93),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small, medium and large: one tap to a common size for the tool.
class _SizePresets extends StatelessWidget {
  const _SizePresets({
    required this.range,
    required this.value,
    required this.onPick,
  });

  final ({double min, double max}) range;
  final double value;
  final ValueChanged<double> onPick;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _preset(context, 'Small', 0.1),
      _preset(context, 'Medium', 0.3),
      _preset(context, 'Large', 0.6),
    ],
  );

  /// A preset at [fraction] of the tool's range, shown as its initial.
  Widget _preset(BuildContext context, String label, double fraction) {
    final size = (range.min + (range.max - range.min) * fraction)
        .roundToDouble();
    final on = (value - size).abs() < 0.5;
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: 'Size $label',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onPick(size),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 20,
          height: 20,
          margin: const EdgeInsets.all(1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? accent.withValues(alpha: 0.15) : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label[0],
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: on ? accent : const Color(0xFF8E8E93),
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
    final range = kThicknessRange[settings.tool]!;
    // Large tools scale the preview to fit.
    final d = range.max > 30
        ? (settings.currentThickness / range.max * 30).clamp(4.0, 30.0)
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
            color: isEraser
                ? null
                : settings.tool == InkTool.highlighter
                ? settings.color.withValues(alpha: 0.55)
                : settings.color,
            border: isEraser
                ? Border.all(color: const Color(0xFF8E8E93), width: 1.5)
                : null,
          ),
        ),
      ),
    );
  }
}
