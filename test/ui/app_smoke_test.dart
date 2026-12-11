import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/app/waltzjotter_app.dart';

void main() {
  testWidgets('app boots at 100%', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('wheel zoom eases in, indicator tap resets', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('100%'), findsNothing);
    expect(find.text('165%'), findsNothing); // still easing
    await tester.pumpAndSettle();
    expect(find.text('165%'), findsOneWidget);

    await tester.tap(find.text('165%'));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    // Let the settle timer fire.
    await tester.pump(const Duration(milliseconds: 200));
  });
}
