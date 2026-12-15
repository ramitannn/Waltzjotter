import 'package:material_ui/material_ui.dart';

/// App settings: light or dark ([theme], see `LibraryRepository.theme`),
/// and the library's backup and restore.
Future<void> showSettings(
  BuildContext context, {
  required ValueNotifier<String> theme,
  required VoidCallback onBackUp,
  required VoidCallback onRestore,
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
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance', style: heading),
            const SizedBox(height: 8),
            ValueListenableBuilder(
              valueListenable: theme,
              builder: (context, value, _) => SegmentedButton<String>(
                segments: const [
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
                ],
                selected: {value},
                showSelectedIcon: false,
                onSelectionChanged: (s) => theme.value = s.single,
              ),
            ),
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
            // Placeholder: sync is planned, not built (see HANDOFF.md).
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
