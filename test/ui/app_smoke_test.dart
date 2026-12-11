import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('lasso selects a stroke and Delete removes it', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    await drawLine(tester);
    await tester.tap(find.byTooltip('Lasso: select, move, delete'));
    await tester.pump();
    await lassoAroundLine(tester);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(find.text('Delete'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('pen barrel button erases by default', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    await drawLine(tester);

    // Stylus drag across the line with the barrel button held.
    final pen = await tester.startGesture(
      const Offset(200, 150),
      kind: PointerDeviceKind.stylus,
      buttons: kPrimaryButton | kSecondaryButton,
    );
    for (var y = 160.0; y <= 250; y += 10) {
      await pen.moveTo(Offset(200, y));
    }
    await pen.up();
    await tester.pump();
    // Let palm rejection's grace period pass before using the mouse.
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('Lasso: select, move, delete'));
    await tester.pump();
    await lassoAroundLine(tester);
    expect(find.text('Delete'), findsNothing); // nothing left to select
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('palette docks to the side it is dragged to', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    double penX() => tester.getCenter(find.byTooltip('Pen')).dx;
    expect(penX(), greaterThan(width / 2));

    await tester.drag(
      find.byTooltip('Drag to move the palette'),
      Offset(-width * 0.8, 0),
    );
    await tester.pumpAndSettle();
    expect(penX(), lessThan(width / 2));

    await tester.drag(
      find.byTooltip('Drag to move the palette'),
      Offset(width * 0.3, 0),
    );
    await tester.pumpAndSettle();
    expect(penX(), lessThan(width / 2)); // not far enough to switch
  });

  testWidgets('custom colour opens the picker; drawing closes it', (
    tester,
  ) async {
    await tester.pumpWidget(const WaltzjotterApp());
    await tester.tap(find.byTooltip('Custom colour'));
    await tester.pump();
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(find.text('Done'), findsNothing);

    await tester.tap(find.byTooltip('Custom colour'));
    await tester.pump();
    await drawLine(tester);
    expect(find.text('Done'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('undo and redo live on the palette', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    final undo = find.byTooltip('Undo (Ctrl+Z)');
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.undo),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await drawLine(tester);
    await tester.tap(undo);
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.redo),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
    await tester.pump(const Duration(milliseconds: 200));
  });
}

/// Draws a horizontal line from (100, 200) to (300, 200) with the mouse.
Future<void> drawLine(WidgetTester tester) async {
  final mouse = await tester.startGesture(
    const Offset(100, 200),
    kind: PointerDeviceKind.mouse,
  );
  for (var x = 110.0; x <= 300; x += 10) {
    await mouse.moveTo(Offset(x, 200));
  }
  await mouse.up();
  await tester.pump();
}

/// Loops the lasso round the line drawn by [drawLine].
Future<void> lassoAroundLine(WidgetTester tester) async {
  final loop = await tester.startGesture(
    const Offset(80, 170),
    kind: PointerDeviceKind.mouse,
  );
  for (final p in const [
    Offset(320, 170),
    Offset(320, 230),
    Offset(80, 230),
    Offset(80, 172),
  ]) {
    await loop.moveTo(p);
  }
  await loop.up();
  await tester.pump();
}
