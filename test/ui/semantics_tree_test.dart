import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/canvas_view.dart';

/// Ids of semantics nodes that no node lists as a child in traversal order.
///
/// The Windows engine builds its accessibility tree from traversal order
/// only. An orphan there becomes a second root, and the next update that
/// touches it crashes the release build inside flutter_windows.dll. It
/// happens when two OverlayPortal owners (tooltips, slider value indicator)
/// merge into one semantics node: give such widgets their own node.
List<String> orphans(WidgetTester tester) {
  final root = tester
      .binding
      .renderViews
      .first
      .owner!
      .semanticsOwner!
      .rootSemanticsNode!;
  final reached = <int>{};
  final all = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    all.add(n);
    reached.addAll(
      n
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .map((c) => c.id),
    );
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(root);
  return [
    for (final n in all)
      if (n != root && !reached.contains(n.id)) '$n',
  ];
}

void main() {
  late SemanticsHandle handle;

  Future<void> start(WidgetTester tester) async {
    handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1264, 681);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CanvasView()));
    await tester.pumpAndSettle();
  }

  Future<void> hoverAndTap(WidgetTester tester, String tooltip) async {
    final at = tester.getCenter(find.byTooltip(tooltip));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    await tester.pump(const Duration(milliseconds: 200));
    expect(orphans(tester), isEmpty, reason: 'hovering $tooltip');
    await mouse.down(at);
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    await mouse.removePointer();
    expect(orphans(tester), isEmpty, reason: 'after tapping $tooltip');
  }

  testWidgets('no orphaned semantics nodes at startup', (tester) async {
    await start(tester);
    expect(orphans(tester), isEmpty);
    handle.dispose();
  });

  testWidgets('no orphaned semantics nodes across palette states', (
    tester,
  ) async {
    await start(tester);
    for (final tip in [
      'Pen (P)',
      'Marker (M)',
      'Highlighter (H)',
      'Pencil (N)',
      'Crayon (C)',
      'Eraser (E)',
      'Erase only what you touch',
      'Lasso: select, move, delete (V)',
      'Pen (P)',
      'Custom colour',
      'Ruler',
      'Hide ruler',
      'Grid',
      'Hide grid',
      'Drag to move the palette',
      'Insert',
    ]) {
      await hoverAndTap(tester, tip);
    }
    handle.dispose();
  });
}
