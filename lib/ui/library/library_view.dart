import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/domain/models/library.dart';
import 'package:waltzjotter/domain/models/library_search.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/core/theme/radii.dart';
import 'package:waltzjotter/ui/core/theme/text_size.dart';
import 'package:waltzjotter/ui/library/dialogs.dart';
import 'package:waltzjotter/ui/library/page_screen.dart';
import 'package:waltzjotter/ui/settings/settings_dialog.dart';

/// Home screen: a sidebar with the notebook switcher and the notebook's
/// sections, and a grid of the selected section's pages.
class LibraryView extends StatefulWidget {
  const LibraryView({required this.repository, super.key});

  final LibraryRepository repository;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  LibraryRepository get _repo => widget.repository;

  late Notebook _notebook = _repo.notebooks.first;
  late Section? _section = _notebook.sections.firstOrNull;

  // Search.

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searchTextFilled = false;

  String get _query => _search.text.trim();

  void _onSearchChanged(String _) {
    if (!_searchTextFilled && _query.isNotEmpty) {
      _searchTextFilled = true;
      _repo.fillSearchText(); // once: pages saved before search existed
    }
    setState(() {});
  }

  void _clearSearch() {
    _search.clear();
    setState(() {});
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _selectNotebook(Notebook n) => setState(() {
    _notebook = n;
    _section = n.sections.firstOrNull;
  });

  Future<void> _newNotebook() async {
    final title = await askText(context, 'New notebook', 'Notebook');
    if (title != null) _selectNotebook(_repo.addNotebook(title));
  }

  Future<void> _renameNotebook() async {
    final title = await askText(context, 'Rename notebook', _notebook.title);
    if (title == null) return;
    setState(() => _notebook.title = title);
    _repo.saveIndex();
  }

  Future<void> _deleteNotebook() async {
    if (!await confirmDelete(context, 'notebook "${_notebook.title}"')) return;
    _repo.deleteNotebook(_notebook);
    _selectNotebook(_repo.notebooks.first);
  }

  Future<void> _newSection() async {
    final title = await askText(context, 'New section', 'Section');
    if (title == null) return;
    final s = _repo.addSection(_notebook, title);
    setState(() => _section = s);
  }

  Future<void> _renameSection(Section s) async {
    final title = await askText(context, 'Rename section', s.title);
    if (title == null) return;
    setState(() => s.title = title);
    _repo.saveIndex();
  }

  Future<void> _deleteSection(Section s) async {
    if (!await confirmDelete(context, 'section "${s.title}" and its pages')) {
      return;
    }
    _repo.deleteSection(_notebook, s);
    setState(() {
      if (_section == s) _section = _notebook.sections.firstOrNull;
    });
  }

  Future<void> _newPage(Section s) async {
    final page = _repo.addPage(s, 'Page ${s.pages.length + 1}');
    await _open(page);
  }

  Future<void> _open(PageInfo page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PageScreen(repository: _repo, page: page),
      ),
    );
    if (mounted) setState(() {}); // title or modified time may have changed
  }

  Future<void> _renamePage(PageInfo page) async {
    final title = await askText(context, 'Rename page', page.title);
    if (title == null) return;
    setState(() => page.title = title);
    _repo.saveIndex();
  }

  static const _backupType = XTypeGroup(
    label: 'Waltzjotter backup',
    extensions: ['wjbackup'],
  );

  void _tell(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  /// Writes every notebook to one file the user picks.
  Future<void> _backUp() async {
    final d = DateTime.now();
    final date =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final where = await getSaveLocation(
      suggestedName: 'Waltzjotter $date.wjbackup',
      acceptedTypeGroups: const [_backupType],
    );
    if (where == null) return;
    final path = where.path.toLowerCase().endsWith('.wjbackup')
        ? where.path
        : '${where.path}.wjbackup';
    try {
      await File(path).writeAsBytes(_repo.exportBackup(), flush: true);
    } on FileSystemException catch (e) {
      _tell('Could not back up: ${e.message}');
      return;
    }
    _tell('Backed up to $path');
  }

  /// Adds the notebooks from a backup file beside the current ones.
  Future<void> _restore() async {
    final file = await openFile(acceptedTypeGroups: const [_backupType]);
    if (file == null) return;
    final List<Notebook> added;
    try {
      added = _repo.importBackup(await file.readAsBytes());
    } on FormatException {
      _tell('That file is not a valid Waltzjotter backup. Nothing changed.');
      return;
    } on FileSystemException catch (e) {
      _tell('Could not restore: ${e.message}');
      return;
    }
    if (!mounted) return;
    if (added.isNotEmpty) _selectNotebook(added.first);
    _tell(
      'Added ${added.length} notebook${added.length == 1 ? '' : 's'} '
      'from the backup.',
    );
  }

  /// Copies the library to a folder the user picks (OneDrive, say) and
  /// closes, so the next start opens it there.
  Future<void> _changeFolder() async {
    final path = await getDirectoryPath(confirmButtonText: 'Use folder');
    if (path == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Move the library?'),
        content: Text(
          'Your notebooks are copied to $path, unless it already holds a '
          'Waltzjotter library, which then opens instead. The copy in '
          '${_repo.root.path} stays as it is.\n\n'
          'Waltzjotter closes; open it again to carry on.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Copy and close'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      _repo.moveLibraryTo(Directory(path));
    } on FileSystemException catch (e) {
      _tell('Could not use that folder: ${e.message}');
      return;
    }
    // A restart, not a live swap: the open repository still points here.
    exit(0);
  }

  Future<void> _deletePage(Section s, PageInfo page) async {
    if (!await confirmDelete(context, 'page "${page.title}"')) return;
    setState(() => _repo.deletePage(s, page));
  }

  @override
  Widget build(BuildContext context) {
    final section = _section;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _searchFocus.requestFocus,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 260, child: _sidebar(context)),
              VerticalDivider(width: 1, color: AppChrome.of(context).border),
              Expanded(
                child: _query.isNotEmpty
                    ? _results(context)
                    : section == null
                    ? _emptyHint(
                        context,
                        icon: Icons.folder_outlined,
                        title: 'No sections yet',
                        hint:
                            'Sections hold your pages, like tabs in a binder.',
                        action: FilledButton.icon(
                          onPressed: _newSection,
                          icon: const Icon(Icons.add),
                          label: const Text('New section'),
                        ),
                      )
                    : _pages(context, section),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _results(BuildContext context) {
    final hits = searchLibrary(_repo.notebooks, _query);
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
          child: Text(
            hits.isEmpty
                ? 'No pages match "$_query"'
                : '${hits.length} page${hits.length == 1 ? '' : 's'} '
                      'match "$_query"',
            style: theme.headlineSmall,
          ),
        ),
        if (hits.isEmpty)
          Expanded(
            child: _emptyHint(
              context,
              icon: Icons.search_off,
              title: 'Nothing found',
              hint:
                  'Search looks at page titles and typed text, '
                  'not handwriting. Use To text on ink to make it searchable.',
            ),
          )
        else
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              children: [
                for (final h in hits)
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(h.page.title),
                    subtitle: Text(
                      [
                        '${h.notebook.title} › ${h.section.title}',
                        if (h.snippet.isNotEmpty) h.snippet,
                      ].join('\n'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    isThreeLine: h.snippet.isNotEmpty,
                    onTap: () => _open(h.page),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _sidebar(BuildContext context) {
    final c = AppChrome.of(context);
    final pages = _notebook.sections.fold(0, (n, s) => n + s.pages.length);
    final title = _notebook.title.trim();
    return Material(
      color: c.rail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.medium),
              child: PopupMenuButton<VoidCallback>(
                tooltip: 'Switch notebook',
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  for (final n in _repo.notebooks)
                    CheckedPopupMenuItem(
                      value: () => _selectNotebook(n),
                      checked: n == _notebook,
                      child: Text(n.title),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: _newNotebook,
                    child: const Text('New notebook'),
                  ),
                  PopupMenuItem(
                    value: _renameNotebook,
                    child: const Text('Rename notebook'),
                  ),
                  PopupMenuItem(
                    value: _deleteNotebook,
                    enabled: _repo.notebooks.length > 1,
                    child: const Text('Delete notebook'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    children: [
                      // The notebook's initial on a small tile, as a
                      // Notebook badge: ink on a highlighter square, like
                      // the app icon.
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.highlight,
                          borderRadius: BorderRadius.circular(Radii.small),
                        ),
                        child: Text(
                          title.isEmpty ? '?' : title[0].toUpperCase(),
                          style: const TextStyle(
                            color: AppChrome.onHighlight,
                            fontSize: TextSize.large,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _notebook.title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.text,
                                fontSize: TextSize.ui,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '$pages page${pages == 1 ? '' : 's'}',
                              style: TextStyle(
                                color: c.faint,
                                fontSize: TextSize.meta,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.unfold_more, size: 16, color: c.faint),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _clearSearch,
              },
              child: TextField(
                controller: _search,
                focusNode: _searchFocus,
                onChanged: _onSearchChanged,
                style: const TextStyle(fontSize: TextSize.ui),
                decoration: InputDecoration(
                  hintText: 'Search',
                  prefixIcon: Icon(Icons.search, size: 18, color: c.muted),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 32,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  fillColor: c.selected,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.medium),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: _search.text.isEmpty
                      ? _KeyHint('Ctrl+F', color: c.faint)
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: _clearSearch,
                        ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 6, 0),
            child: Row(
              children: [
                Text('Sections', style: Theme.of(context).textTheme.labelLarge),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  tooltip: 'New section',
                  icon: const Icon(Icons.add),
                  onPressed: _newSection,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final s in _notebook.sections)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: ListTile(
                      selected: s == _section,
                      minTileHeight: 34,
                      contentPadding: const EdgeInsets.only(left: 10),
                      leading: Icon(
                        Icons.folder_outlined,
                        size: 18,
                        color: c.highlight,
                      ),
                      title: Text(s.title, overflow: TextOverflow.ellipsis),
                      onTap: () => setState(() => _section = s),
                      trailing: _menu([
                        ('Rename', () => _renameSection(s)),
                        ('Delete', () => _deleteSection(s)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
            child: ListTile(
              minTileHeight: 34,
              contentPadding: const EdgeInsets.only(left: 10),
              leading: const Icon(Icons.settings_outlined, size: 18),
              title: const Text('Settings'),
              onTap: () => showSettings(
                context,
                theme: _repo.theme,
                grid: _repo.grid,
                paletteSide: _repo.paletteSide,
                onBackUp: _backUp,
                onRestore: _restore,
                libraryFolder: _repo.root.path,
                onChangeFolder: _changeFolder,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pages(BuildContext context, Section section) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppChrome.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 20),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        section.title,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${section.pages.length}',
                      style: TextStyle(fontSize: TextSize.lead, color: c.faint),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _newPage(section),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New page'),
              ),
            ],
          ),
        ),
        Expanded(
          child: section.pages.isEmpty
              ? _emptyHint(
                  context,
                  icon: Icons.edit_note,
                  title: 'No pages yet',
                  hint:
                      'Each page is an infinite canvas. '
                      'Write with the pen, pan and zoom with your fingers.',
                )
              : GridView.extent(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                  maxCrossAxisExtent: 220,
                  childAspectRatio: 0.82,
                  mainAxisSpacing: 20,
                  crossAxisSpacing: 20,
                  children: [
                    for (final p in section.pages)
                      _card(section, p, dark: dark),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _emptyHint(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String hint,
    Widget? action,
  }) {
    final theme = Theme.of(context);
    final c = AppChrome.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: c.faint),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: TextSize.ui, color: c.muted),
            ),
            if (action != null) ...[const SizedBox(height: 16), action],
          ],
        ),
      ),
    );
  }

  Widget _card(Section section, PageInfo p, {required bool dark}) {
    final light = _repo.thumbnailFile(p);
    final darkThumb = _repo.thumbnailFile(p, dark: true);
    // In dark mode, the light preview shows until the dark one is first
    // drawn; with no preview at all, the theme's own paper shows.
    final useDark = dark && (darkThumb.existsSync() || !light.existsSync());
    return _PageCard(
      page: p,
      thumbnail: useDark ? darkThumb : light,
      darkPaper: useDark,
      onOpen: () => _open(p),
      menu: _menu([
        ('Rename', () => _renamePage(p)),
        ('Delete', () => _deletePage(section, p)),
      ]),
    );
  }

  static Widget _menu(List<(String, VoidCallback)> items) =>
      PopupMenuButton<VoidCallback>(
        tooltip: 'More',
        icon: const Icon(Icons.more_horiz, size: 18),
        style: IconButton.styleFrom(visualDensity: VisualDensity.compact),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          for (final (label, action) in items)
            PopupMenuItem(value: action, child: Text(label)),
        ],
      );
}

class _PageCard extends StatefulWidget {
  const _PageCard({
    required this.page,
    required this.thumbnail,
    required this.darkPaper,
    required this.onOpen,
    required this.menu,
  });

  final PageInfo page;

  /// Preview image; a placeholder shows until the page is first left.
  final File thumbnail;

  /// The preview is drawn on dark paper.
  final bool darkPaper;
  final VoidCallback onOpen;
  final Widget menu;

  @override
  State<_PageCard> createState() => _PageCardState();
}

class _PageCardState extends State<_PageCard> {
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AppChrome.of(context);
    final d = widget.page.modified;
    final thumb = widget.thumbnail;
    final radius = BorderRadius.circular(Radii.large);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: radius,
          border: Border.all(
            color: _hover ? c.faint.withValues(alpha: 0.5) : c.border,
          ),
          boxShadow: _hover
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.medium),
                      child: ColoredBox(
                        // The paper the preview was drawn on.
                        color: widget.darkPaper
                            ? AppColors.darkCanvas
                            : AppColors.canvas,
                        child: thumb.existsSync()
                            ? Padding(
                                padding: const EdgeInsets.all(8),
                                child: Image.file(thumb, fit: BoxFit.contain),
                              )
                            : Icon(
                                Icons.gesture,
                                size: 36,
                                color: c.faint.withValues(alpha: 0.4),
                              ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.page.title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.text,
                                fontSize: TextSize.ui,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${d.day} ${_months[d.month - 1]} ${d.year}',
                              style: TextStyle(
                                color: c.faint,
                                fontSize: TextSize.meta,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Faint until hovered, never hidden: a finger cannot
                      // hover.
                      AnimatedOpacity(
                        opacity: _hover ? 1 : 0.45,
                        duration: const Duration(milliseconds: 120),
                        child: widget.menu,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A keyboard shortcut shown as plain faint text, as macOS menus do.
class _KeyHint extends StatelessWidget {
  const _KeyHint(this.keys, {required this.color});

  final String keys;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Center(
        widthFactor: 1,
        child: Text(
          keys,
          style: TextStyle(fontSize: TextSize.tiny, color: color),
        ),
      ),
    );
  }
}
