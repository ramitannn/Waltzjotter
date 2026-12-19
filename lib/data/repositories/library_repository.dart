import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:waltzjotter/data/services/backup_codec.dart';
import 'package:waltzjotter/data/services/page_codec.dart';
import 'package:waltzjotter/domain/models/library.dart';
import 'package:waltzjotter/domain/models/page_content.dart';

/// Notebooks on disk, as plain files under [root]:
///
/// - `library.json`: every notebook, section and page title, in order.
/// - `pages/<id>.wjp`: one [PageCodec] blob per page, read only when the
///   page opens.
/// - `images/<id>.<ext>`: pictures placed on pages, by image id.
/// - `thumbs/<id>.png`, `thumbs/<id>-dark.png`: page previews for the
///   library grid, on light and on dark paper.
/// - `settings.json`: app preferences, kept apart so backups never carry
///   them. It lives in [settingsDir], which stays in `%APPDATA%` when the
///   library is moved (see [moveLibraryTo]).
///
/// Every write goes to a temporary file that then replaces the real one,
/// so a crash mid-write never leaves a half-written file. A file that
/// fails to parse is renamed aside (`.corrupt-<ms>`), never overwritten.
///
/// shortcut: synchronous IO on the UI thread; fine for pages up to a few
/// MB, move writes to an isolate if saving ever shows up in frame times.
class LibraryRepository {
  LibraryRepository(this.root, {Directory? settingsDir})
    : settingsDir = settingsDir ?? root;

  /// `%APPDATA%\Waltzjotter`, or the library folder chosen there.
  factory LibraryRepository.appData() {
    final home = Directory(
      '${Platform.environment['APPDATA'] ?? Directory.current.path}'
      '${Platform.pathSeparator}Waltzjotter',
    );
    final chosen = _readPrefs(_settingsFile(home))['library'];
    // A missing folder (an unmounted drive) falls back to the default,
    // which Settings shows.
    return LibraryRepository(
      chosen is String && Directory(chosen).existsSync()
          ? Directory(chosen)
          : home,
      settingsDir: home,
    );
  }

  final Directory root;
  final Directory settingsDir;

  static const int _version = 1;

  /// All notebooks, loaded on first use. Never empty: a new library starts
  /// with one notebook and one section.
  late final List<Notebook> notebooks = _loadIndex();

  File get _index => File(_path('library.json'));

  File _pageFile(PageInfo page) => File(_path('pages', '${page.id}.wjp'));

  String _path(String a, [String? b]) =>
      [root.path, a, ?b].join(Platform.pathSeparator);

  // Preferences.

  /// Light or dark: 'system' (follow Windows), 'light' or 'dark'. Every
  /// preference is saved to `settings.json` on every change.
  late final ValueNotifier<String> theme = _pref('theme', const [
    'system',
    'light',
    'dark',
  ]);

  /// Page background: 'none', 'dots', 'squares' or 'lines'.
  late final ValueNotifier<String> grid = _pref('grid', const [
    'none',
    'dots',
    'squares',
    'lines',
  ]);

  /// Side the pen palette docks to: 'right' or 'left'.
  late final ValueNotifier<String> paletteSide = _pref('palette', const [
    'right',
    'left',
  ]);

  /// A4 sheet guide on the canvas, also the PDF's sheets: 'portrait',
  /// 'landscape' or 'off' (PDF then uses portrait).
  late final ValueNotifier<String> sheets = _pref('sheets', const [
    'portrait',
    'landscape',
    'off',
  ]);

  /// Pen tuning, by the `PressureCurve` and `PenButtonAction` names, and
  /// the predicted pen tip ('on' or 'off').
  late final ValueNotifier<String> pressureCurve = _pref('pressure', const [
    'normal',
    'light',
    'firm',
  ]);
  late final ValueNotifier<String> penButton = _pref('penButton', const [
    'erase',
    'pan',
    'lasso',
  ]);
  late final ValueNotifier<String> prediction = _pref('prediction', const [
    'on',
    'off',
  ]);

  late final Map<String, Object?> _prefs = _loadPrefs();

  /// A preference stored under [key]; the first of [allowed] when missing
  /// or unknown.
  ValueNotifier<String> _pref(String key, List<String> allowed) {
    final stored = _prefs[key];
    final notifier = ValueNotifier(
      stored is String && allowed.contains(stored) ? stored : allowed.first,
    );
    return notifier..addListener(() {
      _prefs[key] = notifier.value;
      _savePrefs();
    });
  }

  void _savePrefs() =>
      _writeAtomic(_settingsFile(settingsDir), utf8.encode(jsonEncode(_prefs)));

  static File _settingsFile(Directory dir) =>
      File('${dir.path}${Platform.pathSeparator}settings.json');

  /// Reads settings without setting a bad file aside; [_loadPrefs] does
  /// that once the repository opens.
  static Map<String, Object?> _readPrefs(File file) {
    try {
      if (jsonDecode(file.readAsStringSync())
          case final Map<String, Object?> m) {
        return m;
      }
    } on Exception {
      // Missing or unreadable: defaults.
    }
    return {};
  }

  /// Makes [target] the library folder from the next start. The library
  /// is copied there first unless [target] already holds one, which is
  /// then used as it is. The current folder is left untouched.
  void moveLibraryTo(Directory target) {
    if (!File('${target.path}${Platform.pathSeparator}library.json')
        .existsSync()) {
      for (final name in const ['pages', 'images', 'thumbs']) {
        final from = Directory(_path(name));
        if (!from.existsSync()) continue;
        final to = Directory('${target.path}${Platform.pathSeparator}$name')
          ..createSync(recursive: true);
        for (final f in from.listSync().whereType<File>()) {
          f.copySync(
            '${to.path}${Platform.pathSeparator}'
            '${f.uri.pathSegments.last}',
          );
        }
      }
      // The index goes last, so a copy cut short is redone in full.
      _writeAtomic(
        File('${target.path}${Platform.pathSeparator}library.json'),
        utf8.encode(_encodeIndex(notebooks)),
      );
    }
    _prefs['library'] = target.path;
    _savePrefs();
  }

  Map<String, Object?> _loadPrefs() {
    final file = _settingsFile(settingsDir);
    if (file.existsSync()) {
      try {
        if (jsonDecode(file.readAsStringSync())
            case final Map<String, Object?> m) {
          return m;
        }
      } on FormatException {
        _quarantine(file);
      }
    }
    return {};
  }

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
                      if (p.text != null) 'text': p.text,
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
                      text: p['text'] == null ? null : _string(p['text']),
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
    for (final f in [
      _pageFile(page),
      thumbnailFile(page),
      thumbnailFile(page, dark: true),
    ]) {
      if (f.existsSync()) f.deleteSync();
    }
  }

  /// Fills in the search text of pages saved before search existed, by
  /// reading each once. Unreadable pages count as having no text.
  void fillSearchText() {
    var changed = false;
    for (final n in notebooks) {
      for (final s in n.sections) {
        for (final p in s.pages.where((p) => p.text == null)) {
          final f = _pageFile(p);
          try {
            p.text = f.existsSync()
                ? PageCodec.decode(f.readAsBytesSync()).searchText
                : '';
          } on FormatException {
            p.text = '';
          }
          changed = true;
        }
      }
    }
    if (changed) saveIndex();
  }

  // Thumbnails.

  /// The page's preview, on dark paper if [dark]. Backups carry only the
  /// light one; the dark one is redrawn when the page is next left.
  File thumbnailFile(PageInfo page, {bool dark = false}) =>
      File(_path('thumbs', '${page.id}${dark ? '-dark' : ''}.png'));

  /// Stores the page's preview, or removes it when [png] is null (empty
  /// page).
  void saveThumbnail(PageInfo page, Uint8List? png, {bool dark = false}) {
    final f = thumbnailFile(page, dark: dark);
    if (png != null) {
      _writeAtomic(f, png);
    } else if (f.existsSync()) {
      f.deleteSync();
    }
  }

  // Backup.

  /// Folders a backup carries besides the index.
  static const _backupFolders = ['pages', 'images', 'thumbs'];

  /// Every notebook, page, picture and preview, as one `.wjbackup` file.
  Uint8List exportBackup() {
    final files = <String, List<int>>{
      'library.json': utf8.encode(_encodeIndex(notebooks)),
    };
    for (final folder in _backupFolders) {
      final dir = Directory(_path(folder));
      if (!dir.existsSync()) continue;
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        // Skip half-written and quarantined files, and dark previews
        // (redrawn on demand).
        if (name.endsWith('.tmp') ||
            name.contains('.corrupt-') ||
            name.endsWith('-dark.png')) {
          continue;
        }
        files['$folder/$name'] = f.readAsBytesSync();
      }
    }
    return BackupCodec.encode(files);
  }

  /// Adds the backup's notebooks after this library's own, with fresh
  /// ids, so nothing here is ever overwritten; importing twice gives two
  /// copies. Everything is checked before anything is written: a bad
  /// backup throws [FormatException] and changes nothing. Returns the
  /// notebooks added.
  List<Notebook> importBackup(Uint8List bytes) {
    final files = BackupCodec.decode(bytes);
    final index = files['library.json'];
    if (index == null) throw const FormatException('Backup has no library');
    final incoming = _decodeIndex(utf8.decode(index));

    final pages = [
      for (final n in incoming)
        for (final s in n.sections) ...s.pages,
    ];
    for (final p in pages) {
      final blob = files['pages/${p.id}.wjp'];
      if (blob != null) PageCodec.decode(blob); // throws if damaged
    }
    final images = <String, Uint8List>{
      for (final MapEntry(:key, :value) in files.entries)
        if (key.startsWith('images/') &&
            _imageId.hasMatch(key.substring(7)) &&
            imageExtension(value) != null)
          key.substring(7): value,
    };

    // Image ids are random, so an existing file is the same picture.
    for (final MapEntry(:key, :value) in images.entries) {
      final f = File(_path('images', key));
      if (!f.existsSync()) _writeAtomic(f, value);
    }
    final added = [
      for (final n in incoming)
        Notebook(
          id: newId(),
          title: n.title,
          sections: [
            for (final s in n.sections)
              Section(
                id: newId(),
                title: s.title,
                pages: [for (final p in s.pages) _importPage(p, files)],
              ),
          ],
        ),
    ];
    notebooks.addAll(added);
    saveIndex();
    return added;
  }

  PageInfo _importPage(PageInfo old, Map<String, Uint8List> files) {
    final page = PageInfo(
      id: newId(),
      title: old.title,
      created: old.created,
      modified: old.modified,
      text: old.text,
    );
    final blob = files['pages/${old.id}.wjp'];
    if (blob != null) _writeAtomic(_pageFile(page), blob);
    final thumb = files['thumbs/${old.id}.png'];
    if (thumb != null && imageExtension(thumb) == 'png') {
      _writeAtomic(thumbnailFile(page), thumb);
    }
    return page;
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
    page
      ..modified = DateTime.now()
      ..text = content.searchText;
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
