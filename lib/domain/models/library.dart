/// Notebooks hold sections, sections hold pages. Titles and lists are
/// edited in place; the library repository saves them.
final class Notebook {
  Notebook({required this.id, required this.title, List<Section>? sections})
    : sections = sections ?? [];

  final String id;
  String title;
  final List<Section> sections;
}

final class Section {
  Section({required this.id, required this.title, List<PageInfo>? pages})
    : pages = pages ?? [];

  final String id;
  String title;
  final List<PageInfo> pages;
}

/// A page's metadata. Its content is a separate blob, loaded only when
/// the page is opened.
final class PageInfo {
  PageInfo({
    required this.id,
    required this.title,
    required this.created,
    required this.modified,
    this.text,
  });

  final String id;
  String title;
  final DateTime created;
  DateTime modified;

  /// The page's typed text for search, kept in the index so search never
  /// opens page files. Null when not known yet (saved before search).
  String? text;
}
