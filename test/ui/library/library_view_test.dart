import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/core/app_info.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/ui/library/library_view.dart';

import '../semantics_tree_test.dart' show orphans;

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('wj_library_ui_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<LibraryRepository> start(WidgetTester tester) async {
    final repo = LibraryRepository(dir);
    await tester.pumpWidget(MaterialApp(home: LibraryView(repository: repo)));
    return repo;
  }

  testWidgets('new page opens, autosaves and shows in the grid', (
    tester,
  ) async {
    final repo = await start(tester);
    expect(find.text('My notebook'), findsOneWidget);
    expect(find.text('No pages yet'), findsOneWidget);

    await tester.tap(find.text('New page'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget); // page header

    final mouse = await tester.startGesture(
      const Offset(300, 300),
      kind: PointerDeviceKind.mouse,
    );
    for (var x = 310.0; x <= 500; x += 10) {
      await mouse.moveTo(Offset(x, 300));
    }
    await mouse.up();
    await tester.pump(const Duration(seconds: 2)); // past the save delay

    final page = repo.notebooks.single.sections.single.pages.single;
    expect(LibraryRepository(dir).loadPage(page).objects, hasLength(1));

    // Leaving renders the preview; that needs real async for the GPU.
    await tester.tap(find.byTooltip('Back to library'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    expect(repo.thumbnailFile(page).existsSync(), isTrue);
    expect(find.text('Page 1'), findsOneWidget); // card
    expect(find.text('No pages yet'), findsNothing);
  });

  testWidgets('settings switch the theme; sync is coming soon', (tester) async {
    final repo = await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Back up library'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    final sync = tester.widget<ListTile>(
      find.ancestor(of: find.text('Sync'), matching: find.byType(ListTile)),
    );
    expect(sync.enabled, isFalse);
    expect(find.text('Coming soon'), findsOneWidget);

    expect(repo.theme.value, 'system');
    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(repo.theme.value, 'dark');
    // Saved: a fresh repository on the same folder reads it back.
    expect(LibraryRepository(dir).theme.value, 'dark');

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Coming soon'), findsNothing);
  });

  testWidgets('settings open the open-source licences', (tester) async {
    await start(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Version $appVersion'), findsOneWidget);
    final view = find.byKey(const Key('about-licences'));
    await tester.ensureVisible(view);
    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('licences-window')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('licences-window')), findsNothing);
    expect(find.text('Back up library'), findsOneWidget); // Settings stays
  });

  testWidgets('sections can be added and selected', (tester) async {
    await start(tester);
    await tester.tap(find.byTooltip('New section'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Recipes',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // In the sidebar and as the heading.
    expect(find.text('Recipes'), findsNWidgets(2));
  });

  testWidgets('search finds pages in any notebook and opens them', (
    tester,
  ) async {
    final repo = LibraryRepository(dir);
    final other = repo.addNotebook('Travel');
    final page = repo.addPage(other.sections.single, 'Packing list');
    await tester.pumpWidget(MaterialApp(home: LibraryView(repository: repo)));
    expect(find.text('Packing list'), findsNothing); // other notebook

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'packing');
    await tester.pump();
    expect(find.text('1 page match "packing"'), findsOneWidget);
    expect(find.text('Packing list'), findsOneWidget);

    await tester.tap(find.text('Packing list'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back to library'), findsOneWidget);
    expect(page.text, ''); // filled in by the first search: no file yet
  });

  testWidgets('no orphaned semantics nodes in the library', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester);
    await tester.pumpAndSettle();
    expect(orphans(tester), isEmpty);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(orphans(tester), isEmpty);
    final licences = find.byKey(const Key('about-licences'));
    await tester.ensureVisible(licences);
    await tester.tap(licences);
    await tester.pumpAndSettle();
    expect(orphans(tester), isEmpty);
    handle.dispose();
  });
}
