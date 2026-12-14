import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/domain/models/library.dart';
import 'package:waltzjotter/domain/models/library_search.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/library/dialogs.dart';
import 'package:waltzjotter/ui/library/page_screen.dart';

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
              const VerticalDivider(width: 1),
              Expanded(
                child: _query.isNotEmpty
                    ? _results(context)
                    : section == null
                    ? Center(
                        child: FilledButton.icon(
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
    final chrome = AppChrome.of(context);
    return Material(
      color: chrome.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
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
              child: ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(
                  _notebook.title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: const Icon(Icons.unfold_more),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _clearSearch,
              },
              child: TextField(
                controller: _search,
                focusNode: _searchFocus,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Search (Ctrl+F)',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: _clearSearch,
                        ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 8, 0),
            child: Row(
              children: [
                Text('Sections', style: Theme.of(context).textTheme.labelLarge),
                const Spacer(),
                IconButton(
                  tooltip: 'New section',
                  icon: const Icon(Icons.add),
                  onPressed: _newSection,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final s in _notebook.sections)
                  ListTile(
                    selected: s == _section,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    title: Text(s.title, overflow: TextOverflow.ellipsis),
                    onTap: () => setState(() => _section = s),
                    trailing: _menu([
                      ('Rename', () => _renameSection(s)),
                      ('Delete', () => _deleteSection(s)),
                    ]),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Placeholder: sync is planned, not built (see HANDOFF.md).
          const ListTile(
            enabled: false,
            leading: Icon(Icons.cloud_sync_outlined),
            title: Text('Sync'),
            subtitle: Text('Coming soon'),
          ),
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: const Text('Back up library'),
            onTap: _backUp,
          ),
          ListTile(
            leading: const Icon(Icons.unarchive_outlined),
            title: const Text('Restore from backup'),
            onTap: _restore,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _pages(BuildContext context, Section section) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  section.title,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              FilledButton.icon(
                onPressed: () => _newPage(section),
                icon: const Icon(Icons.add),
                label: const Text('New page'),
              ),
            ],
          ),
        ),
        Expanded(
          child: section.pages.isEmpty
              ? const Center(child: Text('No pages yet'))
              : GridView.extent(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                  maxCrossAxisExtent: 220,
                  childAspectRatio: 0.8,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  children: [
                    for (final p in section.pages)
                      _PageCard(
                        page: p,
                        thumbnail: _repo.thumbnailFile(p),
                        onOpen: () => _open(p),
                        menu: _menu([
                          ('Rename', () => _renamePage(p)),
                          ('Delete', () => _deletePage(section, p)),
                        ]),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  static Widget _menu(List<(String, VoidCallback)> items) =>
      PopupMenuButton<VoidCallback>(
        tooltip: 'More',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          for (final (label, action) in items)
            PopupMenuItem(value: action, child: Text(label)),
        ],
      );
}

class _PageCard extends StatelessWidget {
  const _PageCard({
    required this.page,
    required this.thumbnail,
    required this.onOpen,
    required this.menu,
  });

  final PageInfo page;

  /// Preview image; a placeholder shows until the page is first left.
  final File thumbnail;
  final VoidCallback onOpen;
  final Widget menu;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    final d = page.modified;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: chrome.surface,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color:
                    AppColors.canvas, // thumbnails are rendered on light paper
                child: thumbnail.existsSync()
                    ? Padding(
                        padding: const EdgeInsets.all(8),
                        child: Image.file(thumbnail, fit: BoxFit.contain),
                      )
                    : const Icon(
                        Icons.gesture,
                        size: 40,
                        color: Color(0x33000000),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          page.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${d.day} ${_months[d.month - 1]} ${d.year}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  menu,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
