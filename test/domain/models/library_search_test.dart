import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/library.dart';
import 'package:waltzjotter/domain/models/library_search.dart';
import 'package:waltzjotter/domain/models/page_content.dart';

void main() {
  PageInfo page(String title, [String? text]) => PageInfo(
    id: title.toLowerCase().replaceAll(' ', ''),
    title: title,
    created: DateTime(2026),
    modified: DateTime(2026),
    text: text,
  );

  final notebooks = [
    Notebook(
      id: 'n',
      title: 'Work',
      sections: [
        Section(
          id: 's',
          title: 'Meetings',
          pages: [
            page('Budget notes', 'Q3 numbers'),
            page('Monday', 'Discuss the budget with Sam before Friday'),
            page('Ideas'),
          ],
        ),
      ],
    ),
  ];

  List<String> titles(String q) =>
      searchLibrary(notebooks, q).map((h) => h.page.title).toList();

  test('title matches come before text matches, ignoring case', () {
    expect(titles('BUDGET'), ['Budget notes', 'Monday']);
  });

  test('every word must match, across title and text', () {
    expect(titles('budget sam'), ['Monday']);
    expect(titles('budget q3'), ['Budget notes']);
    expect(titles('budget zebra'), isEmpty);
    expect(titles('   '), isEmpty);
  });

  test('text hits carry a snippet; title hits do not', () {
    final hits = searchLibrary(notebooks, 'sam');
    expect(hits.single.snippet, contains('budget with Sam'));
    expect(searchLibrary(notebooks, 'ideas').single.snippet, isEmpty);
  });

  test('long text is cut round the match', () {
    final long = [page('Long', '${'x ' * 100}needle${' y' * 100}')];
    final s = searchLibrary([
      Notebook(
        id: 'n',
        title: 'N',
        sections: [Section(id: 's', title: 'S', pages: long)],
      ),
    ], 'needle').single.snippet;
    expect(s, startsWith('…'));
    expect(s, endsWith('…'));
    expect(s, contains('needle'));
  });

  test('a page\'s search text is its typed text, not its ink', () {
    const box = Box(x: 0, y: 0, width: 10, height: 10);
    final content = PageContent([
      TextBlock(box: box, text: ' Heading '),
      StickyNote(box: box, text: 'Buy milk'),
      StickyNote(box: box),
      ShapeObj(box: box, kind: ShapeKind.rectangle),
    ]);
    expect(content.searchText, 'Heading\nBuy milk');
  });
}
