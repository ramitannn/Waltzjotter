import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/canvas_view.dart' show gridStyles;

/// App settings: light or dark ([theme]), page [grid] and [paletteSide]
/// (see `LibraryRepository`), the library's backup and restore, and the
/// folder it lives in ([libraryFolder]).
Future<void> showSettings(
  BuildContext context, {
  required ValueNotifier<String> theme,
  required ValueNotifier<String> grid,
  required ValueNotifier<String> paletteSide,
  required VoidCallback onBackUp,
  required VoidCallback onRestore,
  required String libraryFolder,
  required VoidCallback onChangeFolder,
}) => showDialog<void>(
  context: context,
  builder: (c) {
    final heading = Theme.of(c).textTheme.titleSmall;
    // Closes settings first, so the file dialog and its message show on
    // the library.
    VoidCallback closeThen(VoidCallback action) => () {
      Navigator.of(c).pop();
      action();
    };
    return AlertDialog(
      title: const Text('Settings'),
      // Scrolls on short windows (720 px on the Spin 3).
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance', style: heading),
            const SizedBox(height: 8),
            _choice(theme, const [
              ButtonSegment(
                value: 'system',
                label: Text('System'),
                icon: Icon(Icons.brightness_auto_outlined),
              ),
              ButtonSegment(
                value: 'light',
                label: Text('Light'),
                icon: Icon(Icons.light_mode_outlined),
              ),
              ButtonSegment(
                value: 'dark',
                label: Text('Dark'),
                icon: Icon(Icons.dark_mode_outlined),
              ),
            ]),
            const SizedBox(height: 20),
            Text('Page grid', style: heading),
            const SizedBox(height: 8),
            _choice(grid, [
              for (final (value, label) in gridStyles)
                ButtonSegment(value: value, label: Text(label)),
            ]),
            const SizedBox(height: 20),
            Text('Pen palette', style: heading),
            const SizedBox(height: 8),
            _choice(paletteSide, const [
              ButtonSegment(
                value: 'left',
                label: Text('Left'),
                icon: Icon(Icons.align_horizontal_left),
              ),
              ButtonSegment(
                value: 'right',
                label: Text('Right'),
                icon: Icon(Icons.align_horizontal_right),
              ),
            ]),
            const SizedBox(height: 20),
            Text('Library', style: heading),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Back up library'),
              onTap: closeThen(onBackUp),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.unarchive_outlined),
              title: const Text('Restore from backup'),
              onTap: closeThen(onRestore),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_outlined),
              title: const Text('Library folder'),
              subtitle: Text(libraryFolder),
              onTap: closeThen(onChangeFolder),
            ),
            // Placeholder: sync is planned, not built (see docs/HANDOFF.md).
            const ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: false,
              leading: Icon(Icons.cloud_sync_outlined),
              title: Text('Sync'),
              subtitle: Text('Coming soon'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  },
);

/// One preference as a row of segments.
Widget _choice(
  ValueNotifier<String> pref,
  List<ButtonSegment<String>> segments,
) => ValueListenableBuilder(
  valueListenable: pref,
  builder: (context, value, _) => SegmentedButton<String>(
    segments: segments,
    selected: {value},
    showSelectedIcon: false,
    onSelectionChanged: (s) => pref.value = s.single,
  ),
);
