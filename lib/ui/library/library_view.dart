import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/domain/models/library.dart';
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

  Future<void> _deletePage(Section s, PageInfo page) async {
    if (!await confirmDelete(context, 'page "${page.title}"')) return;
    setState(() => _repo.deletePage(s, page));
  }

  @override
  Widget build(BuildContext context) {
    final section = _section;
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 260, child: _sidebar(context)),
          const VerticalDivider(width: 1),
          Expanded(
            child: section == null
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
    );
  }

  Widget _sidebar(BuildContext context) {
    return Material(
      color: AppColors.chrome,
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
    required this.onOpen,
    required this.menu,
  });

  final PageInfo page;
  final VoidCallback onOpen;
  final Widget menu;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final d = page.modified;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: AppColors.chrome,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Thumbnails arrive in step 7.
            const Expanded(
              child: ColoredBox(
                color: AppColors.canvas,
                child: Icon(Icons.gesture, size: 40, color: Color(0x33000000)),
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
