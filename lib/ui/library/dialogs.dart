import 'package:material_ui/material_ui.dart';

/// Asks for a title. Returns the trimmed text, or null if cancelled or
/// left blank.
Future<String?> askText(
  BuildContext context,
  String heading,
  String initial,
) async {
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  void done(BuildContext c) => Navigator.of(c).pop(controller.text.trim());
  final text = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(heading),
      content: TextField(
        controller: controller,
        autofocus: true,
        onSubmitted: (_) => done(c),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: () => done(c), child: const Text('OK')),
      ],
    ),
  );
  // Not disposed here: the dialog still reads it during its exit animation.
  return text == null || text.isEmpty ? null : text;
}

/// Asks before deleting. True only if the user confirmed.
Future<bool> confirmDelete(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Delete $what?'),
      content: const Text('This cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(c).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
