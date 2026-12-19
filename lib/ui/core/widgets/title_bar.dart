import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/text_size.dart';
import 'package:window_manager/window_manager.dart'
    show DragToMoveArea, MaximizeButtonArea, WindowCaptionButton, WindowManager;
import 'package:window_manager/window_manager.dart' as wm;

/// The app's own title bar on Windows, where the native one is hidden (see
/// `main.dart`), after Marksource's: the sidebar's rail colour, a centred
/// title, and window buttons on the right. Drag to move, double-click to
/// maximise; Windows 11 opens snap layouts on the maximise button.
///
/// It sits above the navigator, so nothing in it may need an `Overlay`
/// (no tooltips).
class TitleBar extends StatefulWidget {
  const TitleBar({super.key});

  static const double height = 34;

  @override
  State<TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<TitleBar> {
  bool _maximized = false;
  wm.ListenerId? _listener;

  /// Native calls fail in widget tests (no native library); ignore there.
  static T? _native<T>(T Function() body) {
    try {
      return body();
    } on Object {
      return null;
    }
  }

  static wm.Window? get _window =>
      _native<wm.Window?>(() => WindowManager.instance.getCurrent());

  @override
  void initState() {
    super.initState();
    _maximized = _native<bool?>(() => _window?.isMaximized) ?? false;
    _listener = _native(
      () => WindowManager.instance.addListener((event) {
        if (event is wm.WindowMaximizedEvent ||
            event is wm.WindowRestoredEvent) {
          final m = _native<bool?>(() => _window?.isMaximized) ?? false;
          if (m != _maximized && mounted) setState(() => _maximized = m);
        }
      }),
    );
  }

  @override
  void dispose() {
    final id = _listener;
    if (id != null) _native(() => WindowManager.instance.removeListener(id));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppChrome.of(context);
    final brightness = Theme.of(context).brightness;
    // Keeps the centred title clear of the three window buttons.
    const clear = 3 * 46.0 + 12;
    return Material(
      color: c.rail,
      child: Container(
        height: TitleBar.height,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Stack(
          children: [
            // The whole bar moves the window; the buttons sit on top.
            Positioned.fill(
              child: DragToMoveArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: clear),
                  child: Center(
                    child: Text(
                      'Waltzjotter',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: TextSize.meta, color: c.muted),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                const SizedBox(width: 12),
                const IgnorePointer(
                  child: Image(
                    image: AssetImage('assets/icons/app_icon.png'),
                    width: 18,
                    height: 18,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                const Spacer(),
                WindowCaptionButton.minimize(
                  brightness: brightness,
                  onPressed: () => _native(() => _window?.minimize()),
                ),
                MaximizeButtonArea(
                  child: _maximized
                      ? WindowCaptionButton.unmaximize(
                          brightness: brightness,
                          onPressed: () => _native(() => _window?.unmaximize()),
                        )
                      : WindowCaptionButton.maximize(
                          brightness: brightness,
                          onPressed: () => _native(() => _window?.maximize()),
                        ),
                ),
                WindowCaptionButton.close(
                  brightness: brightness,
                  onPressed: () => _native(() => _window?.close()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
