import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/app/waltzjotter_app.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/ui/canvas/painting/brush_shaders.dart';
import 'package:waltzjotter/ui/dev/brush_sheet.dart';
import 'package:waltzjotter/ui/dev/handwriting_check.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BrushShaders.load();
  if (kBrushSheet) {
    await writeBrushSheet();
    exit(0);
  }
  runApp(WaltzjotterApp(repository: LibraryRepository.appData()));
  if (kHandwritingCheck) {
    await runHandwritingCheck();
    exit(0);
  }
}
