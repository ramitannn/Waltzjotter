import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/ui/canvas/tools/ink_tool.dart';

/// Lists the canvas keyboard shortcuts. Keep in step with the bindings in
/// `CanvasView`.
Future<void> showShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (c) {
    final rows = [
      for (final t in InkTool.values)
        (
          t.shortcut.toUpperCase(),
          t.name[0].toUpperCase() + t.name.substring(1),
        ),
      ('Ctrl+Z', 'Undo'),
      ('Ctrl+Y', 'Redo'),
      ('Ctrl+V', 'Paste a picture'),
      ('Delete', 'Delete the selection'),
      ('Esc', 'Deselect, or stop editing text'),
    ];
    final keyStyle = TextStyle(
      fontWeight: FontWeight.w600,
      color: Theme.of(c).colorScheme.primary,
    );
    return AlertDialog(
      scrollable: true, // short windows
      title: const Text('Keyboard shortcuts'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (keys, action) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(width: 72, child: Text(keys, style: keyStyle)),
                    Expanded(child: Text(action)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  },
);
