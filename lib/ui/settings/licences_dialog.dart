import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/core/app_info.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/radii.dart';
import 'package:waltzjotter/ui/core/theme/text_size.dart';

/// The open-source licences, in the app's own look (ported from
/// Marksource): packages on the left with a search box, the chosen
/// package's licences on the right, Esc closes. Replaces Flutter's
/// `showLicensePage`, which ignores the theme and re-flows licence files
/// written with hard line breaks: here each text is shown as written.
Future<void> showLicences(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const LicencesWindow());

/// Licences grouped by package, package names sorted ignoring case.
Future<List<(String, List<LicenseEntry>)>> loadLicences() async {
  final byPackage = <String, List<LicenseEntry>>{};
  await for (final entry in LicenseRegistry.licenses) {
    for (final p in entry.packages) {
      (byPackage[p] ??= []).add(entry);
    }
  }
  final names = byPackage.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [for (final n in names) (n, byPackage[n]!)];
}

/// The text of one licence, laid out as its file was: entries registered
/// with line breaks keep them; others are rebuilt from their paragraphs.
String licenceText(LicenseEntry entry) {
  if (entry is LicenseEntryWithLineBreaks) return entry.text.trimRight();
  return [
    for (final p in entry.paragraphs)
      p.indent == LicenseParagraph.centeredIndent
          ? p.text
          : '${'    ' * p.indent}${p.text}',
  ].join('\n\n');
}

class LicencesWindow extends StatefulWidget {
  const LicencesWindow({super.key});

  @override
  State<LicencesWindow> createState() => _LicencesWindowState();
}

class _LicencesWindowState extends State<LicencesWindow> {
  late final Future<List<(String, List<LicenseEntry>)>> _licences =
      loadLicences();
  final _search = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final chrome = AppChrome.of(context);
      final width = (c.maxWidth - 48).clamp(320.0, 1040.0);
      final height = (c.maxHeight - 48).clamp(320.0, 760.0);
      return Center(
        child: Material(
          key: const Key('licences-window'),
          color: chrome.surface,
          elevation: 24,
          shadowColor: Colors.black,
          borderRadius: BorderRadius.circular(Radii.large),
          clipBehavior: Clip.antiAlias,
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.large),
              border: Border.all(color: chrome.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _titleBar(context, chrome),
                Divider(height: 1, color: chrome.border),
                Expanded(
                  child: FutureBuilder(
                    future: _licences,
                    builder: (context, snap) {
                      final all = snap.data;
                      if (all == null) {
                        return const Center(child: Text('Loading licences...'));
                      }
                      return _body(all, width, chrome);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _titleBar(BuildContext context, AppChrome chrome) => Container(
    height: 38,
    color: chrome.rail,
    child: Stack(
      children: [
        Center(
          child: Text(
            'Open-source licences - $appName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: chrome.muted,
              fontSize: TextSize.meta,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            key: const Key('licences-close'),
            tooltip: 'Close (Esc)',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 18),
          ),
        ),
      ],
    ),
  );

  Widget _body(
    List<(String, List<LicenseEntry>)> all,
    double width,
    AppChrome chrome,
  ) {
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final p in all)
        if (q.isEmpty || p.$1.toLowerCase().contains(q)) p,
    ];
    final selected = all
        .where((p) => p.$1 == (_selected ?? all.firstOrNull?.$1))
        .firstOrNull;
    final listWidth = (width * 0.3).clamp(180.0, 280.0);
    final meta = TextStyle(color: chrome.muted, fontSize: TextSize.meta);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: listWidth,
          color: chrome.rail,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                child: Row(
                  children: [
                    Image.asset('assets/icons/app_icon.png', width: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            'Version $appVersion',
                            maxLines: 1,
                            style: meta.copyWith(color: chrome.faint),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Built with Flutter and ${all.length} open-source '
                  'packages.',
                  style: meta,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: TextField(
                  key: const Key('licences-search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search packages',
                    prefixIcon: Icon(Icons.search, size: 18),
                    prefixIconConstraints: BoxConstraints(
                      minWidth: 34,
                      minHeight: 32,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No package matches.',
                          style: TextStyle(color: chrome.faint),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 12),
                        itemCount: shown.length,
                        itemExtent: 44,
                        itemBuilder: (context, i) {
                          final (name, entries) = shown[i];
                          return _PackageRow(
                            name: name,
                            count: entries.length,
                            selected: name == selected?.$1,
                            onTap: () => setState(() => _selected = name),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: chrome.border),
        Expanded(
          child: selected == null
              ? const SizedBox.shrink()
              : _LicenceDetail(
                  key: ValueKey(selected.$1),
                  name: selected.$1,
                  entries: selected.$2,
                ),
        ),
      ],
    );
  }
}

class _PackageRow extends StatefulWidget {
  const _PackageRow({
    required this.name,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PackageRow> createState() => _PackageRowState();
}

class _PackageRowState extends State<_PackageRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        key: Key('licence-${widget.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: widget.selected
                ? chrome.marked
                : _hover
                ? chrome.hover
                : null,
            borderRadius: BorderRadius.circular(Radii.medium),
          ),
          child: Row(
            children: [
              // The highlighter bar of the open row.
              Container(
                width: 3,
                height: 22,
                decoration: BoxDecoration(
                  color: widget.selected ? chrome.highlight : null,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.selected ? chrome.text : chrome.muted,
                    fontWeight: widget.selected ? FontWeight.w600 : null,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6, right: 10),
                child: Text(
                  '${widget.count}',
                  style: TextStyle(
                    color: chrome.faint,
                    fontSize: TextSize.meta,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LicenceDetail extends StatelessWidget {
  const _LicenceDetail({required this.name, required this.entries, super.key});

  final String name;
  final List<LicenseEntry> entries;

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    final mono = TextStyle(
      fontFamily: 'Consolas',
      fontFamilyFallback: const ['Cascadia Mono', 'Courier New'],
      fontSize: TextSize.meta,
      height: 1.5,
      color: chrome.text,
    );
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
        children: [
          Text(
            name,
            key: const Key('licence-title'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            entries.length == 1 ? '1 licence' : '${entries.length} licences',
            style: TextStyle(color: chrome.faint),
          ),
          const SizedBox(height: 18),
          for (final e in entries)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: chrome.page,
                borderRadius: BorderRadius.circular(Radii.medium),
                border: Border.all(color: chrome.border),
              ),
              child: SingleChildScrollView(
                // Long lines scroll sideways rather than re-flow.
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Text(licenceText(e), style: mono),
              ),
            ),
        ],
      ),
    );
  }
}
