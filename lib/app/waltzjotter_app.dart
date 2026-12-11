import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/dev/pen_spike_view.dart';

/// Root widget. Routing and dependency setup will live here.
class WaltzjotterApp extends StatelessWidget {
  const WaltzjotterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Waltzjotter',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Temporary: step 0 pen spike. Replaced by the library view in step 5.
      home: const PenSpikeView(),
    );
  }
}
