import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';

/// Custom colour picker: a saturation/brightness square over a hue strip.
/// Reports every change while dragging, so the palette updates live.
class ColorPickerPanel extends StatefulWidget {
  const ColorPickerPanel({
    required this.color,
    required this.onChanged,
    required this.onClose,
    super.key,
  });

  final Color color;
  final ValueChanged<Color> onChanged;
  final VoidCallback onClose;

  @override
  State<ColorPickerPanel> createState() => _ColorPickerPanelState();
}

class _ColorPickerPanelState extends State<ColorPickerPanel> {
  static const double _width = 220;
  static const double _squareHeight = 150;
  static const double _hueHeight = 22;

  late HSVColor _hsv = HSVColor.fromColor(widget.color);

  @override
  void didUpdateWidget(ColorPickerPanel old) {
    super.didUpdateWidget(old);
    // Keep our own hue unless the colour changed from outside: greys and
    // black carry no hue, and resetting from them would lose it.
    if (widget.color.toARGB32() != _hsv.toColor().toARGB32()) {
      _hsv = HSVColor.fromColor(widget.color);
    }
  }

  void _set(HSVColor hsv) {
    setState(() => _hsv = hsv);
    widget.onChanged(hsv.toColor());
  }

  void _onSquare(Offset p) => _set(
    _hsv
        .withSaturation((p.dx / _width).clamp(0.0, 1.0))
        .withValue(1 - (p.dy / _squareHeight).clamp(0.0, 1.0)),
  );

  void _onHue(Offset p) =>
      _set(_hsv.withHue((p.dx / _width).clamp(0.0, 1.0) * 359.9));

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    final hueColor = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    return Material(
      color: chrome.surface,
      elevation: 6,
      shadowColor: const Color(0x33000000),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DragArea(
              size: const Size(_width, _squareHeight),
              onPoint: _onSquare,
              child: CustomPaint(painter: _SquarePainter(hueColor, _hsv)),
            ),
            const SizedBox(height: 12),
            _DragArea(
              size: const Size(_width, _hueHeight),
              onPoint: _onHue,
              child: CustomPaint(painter: _HuePainter(_hsv.hue)),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: _width,
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: _hsv.toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: chrome.border),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: widget.onClose,
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reports the local position of a press or drag, pen or finger alike.
class _DragArea extends StatelessWidget {
  const _DragArea({
    required this.size,
    required this.onPoint,
    required this.child,
  });

  final Size size;
  final ValueChanged<Offset> onPoint;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onPanDown: (d) => onPoint(d.localPosition),
    onPanUpdate: (d) => onPoint(d.localPosition),
    child: SizedBox.fromSize(size: size, child: child),
  );
}

class _SquarePainter extends CustomPainter {
  _SquarePainter(this.hue, this.hsv);

  final Color hue;
  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    canvas
      ..save()
      ..clipRRect(rrect)
      ..drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(colors: [const Color(0xFFFFFFFF), hue])
              .createShader(rect),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xFF000000)],
          ).createShader(rect),
      )
      ..restore();
    final knob = Offset(
      hsv.saturation * size.width,
      (1 - hsv.value) * size.height,
    );
    _knob(canvas, knob, hsv.toColor());
  }

  @override
  bool shouldRepaint(_SquarePainter old) => old.hsv != hsv;
}

class _HuePainter extends CustomPainter {
  _HuePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60)
              HSVColor.fromAHSV(1, h % 360, 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    _knob(
      canvas,
      Offset(hue / 360 * size.width, size.height / 2),
      HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
    );
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}

void _knob(Canvas canvas, Offset c, Color fill) {
  canvas
    ..drawCircle(c, 9, Paint()..color = const Color(0x40000000))
    ..drawCircle(c, 8, Paint()..color = const Color(0xFFFFFFFF))
    ..drawCircle(c, 6, Paint()..color = fill);
}
