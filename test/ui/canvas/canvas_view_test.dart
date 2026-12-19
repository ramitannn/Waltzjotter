import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/geometry/ruler.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/ui/canvas/canvas_view.dart';

void main() {
  testWidgets('canvas opens at 100%', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    expect(find.byTooltip('Clear page'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('Clear asks first and Ctrl+Z brings the page back', (
    tester,
  ) async {
    final page = PageContent([
      TextBlock(
        box: const Box(x: 0, y: 0, width: 100, height: 40),
        text: 'keep me',
      ),
    ]);
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await tester.tap(find.byTooltip('Clear page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(page.objects, hasLength(1));

    await tester.tap(find.byTooltip('Clear page'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
    await tester.pumpAndSettle();
    expect(page.objects, isEmpty);
  });

  testWidgets('Show everything zooms out to fit wide content', (tester) async {
    final page = PageContent([
      TextBlock(
        box: const Box(x: 2000, y: 1000, width: 4000, height: 200),
        text: 'wide',
      ),
    ]);
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await tester.tap(find.text('100%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show everything'));
    await tester.pumpAndSettle();
    // 800 px test window less 48 px padding each side, over 4000 units.
    expect(find.text('18%'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('wheel zoom eases in, indicator tap resets', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('100%'), findsNothing);
    expect(find.text('165%'), findsNothing); // still easing
    await tester.pumpAndSettle();
    expect(find.text('165%'), findsOneWidget);

    await tester.tap(find.text('165%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zoom to 100%'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    // Let the settle timer fire.
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('zooming the page takes keyboard focus back for Ctrl+Z', (
    tester,
  ) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await drawLine(tester);
    Future<void> ctrlZ() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    // Focus lost to something outside the canvas: shortcuts are dead.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await ctrlZ();
    expect(page.objects, hasLength(1));

    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pumpAndSettle();
    await ctrlZ();
    expect(page.objects, isEmpty);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('lasso selects a stroke and Delete removes it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    await drawLine(tester);
    await tester.tap(find.byTooltip('Lasso: select, move, delete (V)'));
    await tester.pump();
    await lassoAroundLine(tester);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(find.text('Delete'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('pen barrel button erases by default', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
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

    await tester.tap(find.byTooltip('Lasso: select, move, delete (V)'));
    await tester.pump();
    await lassoAroundLine(tester);
    expect(find.text('Delete'), findsNothing); // nothing left to select
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('letter keys pick tools', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    double x(String tip) => tester.getCenter(find.byTooltip(tip)).dx;
    // The selected nib slides out of the palette.
    final eraserIdle = x('Eraser (E)');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pumpAndSettle();
    expect(x('Eraser (E)'), isNot(eraserIdle));
    final penIdle = x('Pen (P)');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pumpAndSettle();
    expect(x('Pen (P)'), isNot(penIdle));
    expect(x('Eraser (E)'), eraserIdle);
  });

  testWidgets('size presets set the thickness', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    double thickness() => tester.widget<Slider>(find.byType(Slider)).value;
    await tester.tap(find.bySemanticsLabel('Size Large'));
    await tester.pump();
    expect(thickness(), 15); // pen: 1 + 23 * 0.6, rounded
    await tester.tap(find.bySemanticsLabel('Size Small'));
    await tester.pump();
    expect(thickness(), 3);
  });

  testWidgets('? lists the keyboard shortcuts', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    await tester.tap(find.byTooltip('Keyboard shortcuts'));
    await tester.pumpAndSettle();
    expect(find.text('Highlighter'), findsOneWidget);
    expect(find.text('Ctrl+Z'), findsOneWidget);
  });

  testWidgets('grid style is picked from the top bar', (tester) async {
    final grid = ValueNotifier('none');
    final sheets = ValueNotifier('portrait');
    await tester.pumpWidget(
      MaterialApp(
        home: CanvasView(grid: grid, sheets: sheets),
      ),
    );
    for (final style in ['Squares', 'Lines', 'Dots', 'None']) {
      await tester.tap(find.byTooltip('Grid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(style).last);
      await tester.pumpAndSettle();
      expect(grid.value, style.toLowerCase());
    }
    await tester.tap(find.byTooltip('Grid'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A4 sheets: landscape'));
    await tester.pumpAndSettle();
    expect(sheets.value, 'landscape');
    expect(grid.value, 'none', reason: 'sheets and grid are separate');
  });

  testWidgets('pen tuning starts from and saves to the preferences', (
    tester,
  ) async {
    final curve = ValueNotifier('firm');
    final prediction = ValueNotifier('off');
    await tester.pumpWidget(
      MaterialApp(
        home: CanvasView(pressureCurve: curve, prediction: prediction),
      ),
    );
    await tester.tap(find.byTooltip('Pen settings'));
    await tester.pumpAndSettle();
    expect(find.text('Pressure: firm'), findsOneWidget);
    await tester.tap(find.text('Predict pen tip'));
    await tester.pumpAndSettle();
    expect(prediction.value, 'on');
    expect(curve.value, 'firm');
  });

  testWidgets('palette docks to the side it is dragged to', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    double penX() => tester.getCenter(find.byTooltip('Pen (P)')).dx;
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
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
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
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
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

  testWidgets('a stroke started near the ruler draws along its edge', (
    tester,
  ) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await tester.tap(find.byTooltip('Ruler'));
    await tester.pump();

    // The ruler sits mid-window, level: its top edge is at y = 300 - 36.
    final mouse = await tester.startGesture(
      const Offset(100, 250),
      kind: PointerDeviceKind.mouse,
    );
    for (var x = 110.0; x <= 300; x += 10) {
      await mouse.moveTo(Offset(x, 250 - x / 10)); // wobbly and slanted
    }
    await mouse.up();
    await tester.pump();

    final s = page.strokes.single;
    // Pen at 4 px: the ink's centre line runs 2 px outside the edge.
    const y = 300 - Ruler.width / 2 - 2;
    for (var i = 0; i < s.length; i++) {
      expect(s.y(i), closeTo(y, 1e-3));
    }
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('dragging the ruler moves it and draws nothing', (tester) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await tester.tap(find.byTooltip('Ruler'));
    await tester.pump();

    final mouse = await tester.startGesture(
      const Offset(400, 300),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(const Offset(400, 350));
    await mouse.moveTo(const Offset(400, 400));
    await mouse.up();
    await tester.pump();
    expect(page.objects, isEmpty);

    // Hidden again, the same drag draws.
    await tester.tap(find.byTooltip('Hide ruler'));
    await tester.pump();
    await drawLine(tester);
    expect(page.objects, hasLength(1));
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('ink width does not depend on zoom', (tester) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await drawLine(tester);
    final mouse = TestPointer(9, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pumpAndSettle();
    expect(find.text('165%'), findsOneWidget);
    await drawLine(tester);

    final widths = page.strokes.map((s) => s.maxWidth).toList();
    expect(widths, hasLength(2));
    expect(widths[1], widths[0]);
    await tester.pump(const Duration(milliseconds: 200));
  });

  Future<void> insert(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('Insert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  Future<void> mouseDrag(WidgetTester tester, Offset from, Offset to) async {
    final mouse = await tester.startGesture(
      from,
      kind: PointerDeviceKind.mouse,
    );
    for (var t = 0.25; t <= 1; t += 0.25) {
      await mouse.moveTo(Offset.lerp(from, to, t)!);
    }
    await mouse.up();
    await tester.pump();
  }

  testWidgets('a sticky note is typed into, kept, and edited by a tap', (
    tester,
  ) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await insert(tester, 'Sticky note');
    expect(page.objects, isEmpty); // a draft until editing ends

    await tester.enterText(find.byType(TextField), 'Hello!');
    // Real key presses reach the field, not the canvas shortcuts.
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    final note = page.objects.single as StickyNote;
    expect(note.text, 'Hello');
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Delete'), findsOneWidget); // selected

    // Tap the selected note: editing again, with its text.
    await mouseDrag(tester, const Offset(400, 300), const Offset(400, 300));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('empty text is not added', (tester) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await insert(tester, 'Text');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(page.objects, isEmpty);
  });

  testWidgets('a shape resizes and rotates by its handles, undoably', (
    tester,
  ) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await insert(tester, 'Rectangle');
    // 160 x 120 centred on (400, 300): bottom-right corner at (480, 360).
    await mouseDrag(tester, const Offset(480, 360), const Offset(540, 400));
    var box = (page.objects.single as ShapeObj).box;
    expect([box.x, box.y, box.width, box.height], [320, 240, 220, 160]);

    // Rotate knob sits above the top edge's middle: (430, 240 - 28).
    await mouseDrag(tester, const Offset(430, 212), const Offset(600, 320));
    box = (page.objects.single as ShapeObj).box;
    expect(box.rotation, closeTo(math.pi / 2, 1e-6));

    await tester.tap(find.byTooltip('Undo (Ctrl+Z)'));
    await tester.pump();
    expect((page.objects.single as ShapeObj).box.rotation, 0);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('pressing on an object with the select tool drags it', (
    tester,
  ) async {
    final page = PageContent();
    await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
    await insert(tester, 'Ellipse');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape); // deselect
    await tester.pump();
    await mouseDrag(tester, const Offset(400, 300), const Offset(450, 320));
    final box = (page.objects.single as ShapeObj).box;
    expect([box.centreX, box.centreY], [450, 320]);
    await tester.pump(const Duration(milliseconds: 200));
  });

  group('hold to snap', () {
    /// Draws a wobbly circle with the mouse, then holds still for [hold]
    /// before lifting.
    Future<Stroke> drawCircle(WidgetTester tester, Duration hold) async {
      final page = PageContent();
      await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
      Offset at(int i) => Offset(
        300 + (80 + 4 * math.sin(i * 1.7)) * math.cos(i * math.pi / 24),
        300 + (80 + 4 * math.sin(i * 1.7)) * math.sin(i * math.pi / 24),
      );
      final mouse = await tester.startGesture(
        at(0),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 1; i <= 48; i++) {
        await mouse.moveTo(at(i));
      }
      await tester.pump(hold);
      await mouse.up();
      await tester.pump();
      return page.objects.single as Stroke;
    }

    double radiusSpread(Stroke s) {
      final r = [
        for (var i = 0; i < s.length; i++)
          math.sqrt(math.pow(s.x(i) - 300, 2) + math.pow(s.y(i) - 300, 2)),
      ];
      return r.reduce(math.max) - r.reduce(math.min);
    }

    testWidgets('holding the pen still snaps a circle', (tester) async {
      final s = await drawCircle(tester, const Duration(milliseconds: 600));
      // Resampled every 2 px (the drawing had 49 points) on an ellipse
      // fitted to the wobbly bounds.
      expect(s.length, greaterThan(200));
      expect(radiusSpread(s), lessThan(4));
    });

    testWidgets('lifting straight away keeps the ink as drawn', (tester) async {
      final s = await drawCircle(tester, Duration.zero);
      expect(s.length, 49);
      expect(radiusSpread(s), greaterThan(6));
    });
  });

  group('handwriting to text', () {
    const channel = MethodChannel('waltzjotter/handwriting');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<PageContent> drawAndSelect(WidgetTester tester) async {
      final page = PageContent();
      await tester.pumpWidget(MaterialApp(home: CanvasView(page: page)));
      await drawLine(tester);
      await tester.tap(find.byTooltip('Lasso: select, move, delete (V)'));
      await tester.pump();
      await lassoAroundLine(tester);
      return page;
    }

    testWidgets('replaces the selected ink with recognised text', (
      tester,
    ) async {
      List<Object?>? sent;
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent = call.arguments as List<Object?>;
        return 'hello world';
      });
      final page = await drawAndSelect(tester);
      final color = (page.objects.single as Stroke).color;

      await tester.tap(find.text('To text'));
      await tester.pumpAndSettle();
      expect(sent, hasLength(1)); // one stroke, as flat x, y, pressure, ms
      expect((sent!.single! as List<double>).length % 4, 0);
      final text = page.objects.single as TextBlock;
      expect(text.text, 'hello world');
      expect(text.color, color);
      expect(text.box.x, lessThanOrEqualTo(100)); // where the ink was
    });

    testWidgets('keeps the ink when nothing is recognised', (tester) async {
      messenger.setMockMethodCallHandler(channel, (call) async => '');
      final page = await drawAndSelect(tester);
      await tester.tap(find.text('To text'));
      await tester.pump();
      expect(page.objects.single, isA<Stroke>());
      expect(find.textContaining('No handwriting recognised'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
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
