import 'package:waltzjotter/domain/models/library.dart';

/// A page that matches a search, where it lives, and a bit of its text
/// around the first match (empty when only the title matched).
typedef SearchHit = ({
  Notebook notebook,
  Section section,
  PageInfo page,
  String snippet,
});

/// Pages whose title or text holds every word of [query], ignoring case.
/// Title matches come first, then text matches, each in library order.
List<SearchHit> searchLibrary(List<Notebook> notebooks, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return const [];
  final byTitle = <SearchHit>[];
  final byText = <SearchHit>[];
  for (final n in notebooks) {
    for (final s in n.sections) {
      for (final p in s.pages) {
        final title = p.title.toLowerCase();
        final text = p.text ?? '';
        final all = '$title\n${text.toLowerCase()}';
        if (!words.every(all.contains)) continue;
        final inTitle = words.every(title.contains);
        final hit = (
          notebook: n,
          section: s,
          page: p,
          snippet: inTitle ? '' : _snippet(text, words),
        );
        (inTitle ? byTitle : byText).add(hit);
      }
    }
  }
  return [...byTitle, ...byText];
}

/// About [span] characters of [text] around the first word found, on one
/// line.
String _snippet(String text, List<String> words, {int span = 80}) {
  final lower = text.toLowerCase();
  var at = -1;
  for (final w in words) {
    final i = lower.indexOf(w);
    if (i >= 0 && (at < 0 || i < at)) at = i;
  }
  if (at < 0) return '';
  final start = (at - span ~/ 3).clamp(0, text.length);
  final end = (start + span).clamp(0, text.length);
  final body = text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');
  return '${start > 0 ? '…' : ''}$body${end < text.length ? '…' : ''}';
}
