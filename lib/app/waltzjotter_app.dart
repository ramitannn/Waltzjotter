import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/canvas_view.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';

/// Root widget. Routing and dependency setup will live here.
class WaltzjotterApp extends StatelessWidget {
  const WaltzjotterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Waltzjotter',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Temporary: a single unsaved page. Replaced by the library in step 5.
      home: const CanvasView(),
    );
  }
}
