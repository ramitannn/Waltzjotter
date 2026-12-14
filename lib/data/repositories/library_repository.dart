import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:waltzjotter/data/services/page_codec.dart';
import 'package:waltzjotter/domain/models/library.dart';
import 'package:waltzjotter/domain/models/page_content.dart';

/// Notebooks on disk, as plain files under [root]:
///
/// - `library.json`: every notebook, section and page title, in order.
/// - `pages/<id>.wjp`: one [PageCodec] blob per page, read only when the
///   page opens.
/// - `images/<id>.<ext>`: pictures placed on pages, by image id.
///
/// Every write goes to a temporary file that then replaces the real one,
/// so a crash mid-write never leaves a half-written file. A file that
/// fails to parse is renamed aside (`.corrupt-<ms>`), never overwritten.
///
/// shortcut: synchronous IO on the UI thread; fine for pages up to a few
/// MB, move writes to an isolate if saving ever shows up in frame times.
class LibraryRepository {
  LibraryRepository(this.root);

  /// `%APPDATA%\Waltzjotter`.
  factory LibraryRepository.appData() => LibraryRepository(
    Directory(
      '${Platform.environment['APPDATA'] ?? Directory.current.path}'
      '${Platform.pathSeparator}Waltzjotter',
    ),
  );

  final Directory root;

  static const int _version = 1;

  /// All notebooks, loaded on first use. Never empty: a new library starts
  /// with one notebook and one section.
  late final List<Notebook> notebooks = _loadIndex();

  File get _index => File(_path('library.json'));

  File _pageFile(PageInfo page) => File(_path('pages', '${page.id}.wjp'));

  String _path(String a, [String? b]) =>
      [root.path, a, ?b].join(Platform.pathSeparator);

  // Index.

  List<Notebook> _loadIndex() {
    final file = _index;
    if (file.existsSync()) {
      try {
        return _decodeIndex(file.readAsStringSync());
      } on FormatException {
        _quarantine(file);
      }
    }
    final fresh = [
      Notebook(
        id: newId(),
        title: 'My notebook',
        sections: [Section(id: newId(), title: 'Notes')],
      ),
    ];
    _writeAtomic(file, utf8.encode(_encodeIndex(fresh)));
    return fresh;
  }

  /// Saves titles and order. Call after any change to [notebooks].
  void saveIndex() =>
      _writeAtomic(_index, utf8.encode(_encodeIndex(notebooks)));

  static String _encodeIndex(List<Notebook> notebooks) => jsonEncode({
    'version': _version,
    'notebooks': [
      for (final n in notebooks)
        {
          'id': n.id,
          'title': n.title,
          'sections': [
            for (final s in n.sections)
              {
                'id': s.id,
                'title': s.title,
                'pages': [
                  for (final p in s.pages)
                    {
                      'id': p.id,
                      'title': p.title,
                      'created': p.created.millisecondsSinceEpoch,
                      'modified': p.modified.millisecondsSinceEpoch,
                    },
                ],
              },
          ],
        },
    ],
  });

  /// Throws [FormatException] for anything that is not a valid index.
  static List<Notebook> _decodeIndex(String text) {
    final root = _map(jsonDecode(text));
    if (root['version'] != _version) {
      throw FormatException('Unsupported library version ${root['version']}');
    }
    final notebooks = [
      for (final n in _list(root['notebooks']).map(_map))
        Notebook(
          id: _id(n['id']),
          title: _string(n['title']),
          sections: [
            for (final s in _list(n['sections']).map(_map))
              Section(
                id: _id(s['id']),
                title: _string(s['title']),
                pages: [
                  for (final p in _list(s['pages']).map(_map))
                    PageInfo(
                      id: _id(p['id']),
                      title: _string(p['title']),
                      created: _time(p['created']),
                      modified: _time(p['modified']),
                    ),
                ],
              ),
          ],
        ),
    ];
    if (notebooks.isEmpty) throw const FormatException('No notebooks');
    return notebooks;
  }

  static Map<String, Object?> _map(Object? v) => v is Map<String, Object?>
      ? v
      : throw FormatException('Expected an object: $v');

  static List<Object?> _list(Object? v) =>
      v is List<Object?> ? v : throw FormatException('Expected a list: $v');

  static String _string(Object? v) =>
      v is String ? v : throw FormatException('Expected a string: $v');

  /// Ids become file names, so only letters and digits are allowed.
  static String _id(Object? v) {
    final id = _string(v);
    if (!RegExp(r'^[a-z0-9]+$').hasMatch(id)) {
      throw FormatException('Bad id: $id');
    }
    return id;
  }

  static DateTime _time(Object? v) => v is int
      ? DateTime.fromMillisecondsSinceEpoch(v)
      : throw FormatException('Expected a time: $v');

  // Edits.

  Notebook addNotebook(String title) {
    final n = Notebook(
      id: newId(),
      title: title,
      sections: [Section(id: newId(), title: 'Notes')],
    );
    notebooks.add(n);
    saveIndex();
    return n;
  }

  Section addSection(Notebook notebook, String title) {
    final s = Section(id: newId(), title: title);
    notebook.sections.add(s);
    saveIndex();
    return s;
  }

  PageInfo addPage(Section section, String title) {
    final now = DateTime.now();
    final p = PageInfo(id: newId(), title: title, created: now, modified: now);
    section.pages.add(p);
    saveIndex();
    return p;
  }

  /// Removes [notebook] and deletes all its pages' content.
  void deleteNotebook(Notebook notebook) {
    notebooks.remove(notebook);
    saveIndex();
    for (final s in notebook.sections) {
      s.pages.forEach(_deleteContent);
    }
  }

  /// Removes [section] and deletes all its pages' content.
  void deleteSection(Notebook notebook, Section section) {
    notebook.sections.remove(section);
    saveIndex();
    section.pages.forEach(_deleteContent);
  }

  void deletePage(Section section, PageInfo page) {
    section.pages.remove(page);
    saveIndex();
    _deleteContent(page);
  }

  void _deleteContent(PageInfo page) {
    final f = _pageFile(page);
    if (f.existsSync()) f.deleteSync();
  }

  // Page content.

  /// The page's content; empty if it was never saved. A blob that fails
  /// to decode is renamed aside and the [FormatException] rethrown.
  PageContent loadPage(PageInfo page) {
    final f = _pageFile(page);
    if (!f.existsSync()) return PageContent();
    try {
      return PageCodec.decode(f.readAsBytesSync());
    } on FormatException {
      _quarantine(f);
      rethrow;
    }
  }

  /// Writes the page's content and stamps it modified.
  void savePage(PageInfo page, PageContent content) {
    _writeAtomic(_pageFile(page), PageCodec.encode(content));
    page.modified = DateTime.now();
    saveIndex();
  }

  // Images.

  /// Image ids are file names under `images/`: a [newId] plus extension.
  static final _imageId = RegExp(r'^[a-z0-9]+\.(png|jpg|gif|webp)$');

  /// Stores [bytes] (PNG, JPEG, GIF or WebP; see [imageExtension]) and
  /// returns the image id an `ImageObj` refers to.
  String saveImage(Uint8List bytes) {
    final ext = imageExtension(bytes);
    if (ext == null) throw const FormatException('Not a supported image');
    final id = '${newId()}.$ext';
    _writeAtomic(File(_path('images', id)), bytes);
    return id;
  }

  /// The image's bytes, or null if [id] is malformed or missing.
  Uint8List? loadImage(String id) {
    if (!_imageId.hasMatch(id)) return null;
    final f = File(_path('images', id));
    return f.existsSync() ? f.readAsBytesSync() : null;
  }

  /// File extension for an image format storage accepts, from its first
  /// bytes; null for anything else (BMP included: convert it first).
  static String? imageExtension(Uint8List b) {
    bool starts(List<int> magic, [int at = 0]) {
      if (b.length < at + magic.length) return false;
      for (var i = 0; i < magic.length; i++) {
        if (b[at + i] != magic[i]) return false;
      }
      return true;
    }

    if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
    if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpg';
    if (starts(const [0x47, 0x49, 0x46, 0x38])) return 'gif';
    if (starts(const [0x52, 0x49, 0x46, 0x46]) &&
        starts(const [0x57, 0x45, 0x42, 0x50], 8)) {
      return 'webp';
    }
    return null;
  }

  // Files.

  static void _writeAtomic(File file, List<int> bytes) {
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp')..writeAsBytesSync(bytes, flush: true);
    tmp.renameSync(file.path);
  }

  static void _quarantine(File file) => file.renameSync(
    '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}',
  );

  static final _random = math.Random();

  /// A short unique id: time plus randomness, base 36.
  static String newId() =>
      DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
      _random.nextInt(1 << 32).toRadixString(36).padLeft(7, '0');
}
