import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/domain/models/library.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/ui/canvas/canvas_view.dart';
import 'package:waltzjotter/ui/canvas/painting/canvas_images.dart';
import 'package:waltzjotter/ui/canvas/painting/page_render.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/library/dialogs.dart';

/// One page open for editing. Saves a second after the last edit, and
/// again on leaving the page or closing the app.
class PageScreen extends StatefulWidget {
  const PageScreen({required this.repository, required this.page, super.key});

  final LibraryRepository repository;
  final PageInfo page;

  @override
  State<PageScreen> createState() => _PageScreenState();
}

class _PageScreenState extends State<PageScreen> {
  late final PageContent _content = _load();
  late final AppLifecycleListener _exitListener;

  static const _saveDelay = Duration(seconds: 1);
  Timer? _saveTimer;
  bool _dirty = false;

  /// What the header says about saving: null until the first edit, then
  /// true when on disk, false when the last save failed.
  final _saved = ValueNotifier<bool?>(null);

  PageInfo get _page => widget.page;

  @override
  void initState() {
    super.initState();
    CanvasImages.loader = widget.repository.loadImage;
    _exitListener = AppLifecycleListener(
      onExitRequested: () async {
        _save();
        return AppExitResponse.exit;
      },
    );
  }

  PageContent _load() {
    try {
      return widget.repository.loadPage(_page);
    } on FormatException {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _tell(
          'This page could not be read. The damaged file was kept beside '
          'it, and the page starts empty.',
        ),
      );
      return PageContent();
    }
  }

  /// Edited since it opened, so the library preview is stale.
  bool _edited = false;

  void _onEdited() {
    _dirty = true;
    _edited = true;
    // Saved shows again within a second; no "Saving" flicker per stroke.
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, _save);
  }

  void _save() {
    _saveTimer?.cancel();
    if (!_dirty) return;
    try {
      widget.repository.savePage(_page, _content);
      _dirty = false;
      _saved.value = true;
    } on FileSystemException catch (e) {
      _saved.value = false;
      // Stays dirty, so the next edit or leaving the page tries again.
      if (mounted) _tell('Could not save: ${e.message}');
    }
  }

  @override
  void dispose() {
    _save();
    _exitListener.dispose();
    _saved.dispose();
    CanvasImages.clear();
    CanvasImages.loader = null;
    super.dispose();
  }

  /// Saves, refreshes the library preview if needed, and goes back.
  Future<void> _leave() async {
    _save();
    final repo = widget.repository;
    // Light and dark previews, so the library matches either theme.
    for (final dark in const [false, true]) {
      final thumb = repo.thumbnailFile(_page, dark: dark);
      if (!_edited && thumb.existsSync()) continue;
      try {
        repo.saveThumbnail(
          _page,
          await pageThumbnail(_content, dark: dark),
          dark: dark,
        );
        await FileImage(thumb).evict();
      } on FileSystemException {
        // Only the preview is lost; the page itself is saved.
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _tell(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _rename() async {
    final title = await askText(context, 'Rename page', _page.title);
    if (title == null) return;
    setState(() => _page.title = title);
    widget.repository.saveIndex();
  }

  /// Asks where to save, then writes the page as a PDF.
  Future<void> _exportPdf() async {
    final pdf = await pagePdf(
      _content,
      landscape: widget.repository.sheets.value == 'landscape',
    );
    if (pdf == null) {
      _tell('Nothing to export: the page is empty.');
      return;
    }
    final name = _page.title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
    final where = await getSaveLocation(
      suggestedName: '${name.isEmpty ? 'Page' : name}.pdf',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'PDF', extensions: ['pdf']),
      ],
    );
    if (where == null) return;
    final path = where.path.toLowerCase().endsWith('.pdf')
        ? where.path
        : '${where.path}.pdf';
    try {
      await File(path).writeAsBytes(pdf, flush: true);
    } on FileSystemException catch (e) {
      _tell('Could not export: ${e.message}');
      return;
    }
    _tell('Saved $path');
  }

  @override
  Widget build(BuildContext context) {
    final chrome = AppChrome.of(context);
    return CanvasView(
      page: _content,
      onEdited: _onEdited,
      onSaveImage: widget.repository.saveImage,
      grid: widget.repository.grid,
      paletteSide: widget.repository.paletteSide,
      sheets: widget.repository.sheets,
      pressureCurve: widget.repository.pressureCurve,
      penButton: widget.repository.penButton,
      prediction: widget.repository.prediction,
      header: Material(
        color: chrome.surface,
        elevation: 2,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Back to library',
                icon: const Icon(Icons.arrow_back),
                onPressed: _leave,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: TextButton(
                  onPressed: _rename,
                  child: Text(
                    _page.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: chrome.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder(
                valueListenable: _saved,
                builder: (context, saved, _) => saved == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          saved ? 'Saved' : 'Not saved',
                          style: TextStyle(
                            fontSize: 12,
                            color: saved
                                ? chrome.text.withValues(alpha: 0.5)
                                : Colors.red.shade700,
                          ),
                        ),
                      ),
              ),
              IconButton(
                tooltip: 'Export as PDF',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: _exportPdf,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
