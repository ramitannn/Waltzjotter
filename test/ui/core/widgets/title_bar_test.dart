import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/core/widgets/title_bar.dart';
import 'package:window_manager/window_manager.dart' show WindowCaptionButton;

void main() {
  testWidgets('shows the title and window buttons; native calls are guarded', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: TitleBar()),
      ),
    );
    expect(find.text('Waltzjotter'), findsOneWidget);
    final buttons = find.byType(WindowCaptionButton);
    expect(buttons, findsNWidgets(3));
    // No native window in tests: pressing must not throw.
    for (var i = 0; i < 3; i++) {
      await tester.tap(buttons.at(i));
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
  });
}
