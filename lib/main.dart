import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/app/waltzjotter_app.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/ui/canvas/painting/brush_shaders.dart';
import 'package:waltzjotter/ui/dev/brush_sheet.dart';
import 'package:waltzjotter/ui/dev/handwriting_check.dart';
import 'package:window_manager/window_manager.dart'
    show TitleBarStyle, WindowManager;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BrushShaders.load();
  if (kBrushSheet) {
    await writeBrushSheet();
    exit(0);
  }
  runApp(
    WaltzjotterApp(
      repository: LibraryRepository.appData(),
      customTitleBar: _hideNativeTitleBar(),
    ),
  );
  if (kHandwritingCheck) {
    await runHandwritingCheck();
    exit(0);
  }
}

/// Hides the system title bar so the app draws its own (`TitleBar`).
/// Returns false, keeping the native bar, if the window library is
/// unavailable.
bool _hideNativeTitleBar() {
  if (!Platform.isWindows) return false;
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return false;
    window.titleBarStyle = TitleBarStyle.hidden;
    return true;
  } on Object {
    return false;
  }
}
