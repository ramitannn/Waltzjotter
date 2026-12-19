import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/core/app_info.dart';
import 'package:waltzjotter/ui/canvas/canvas_view.dart' show gridStyles;
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/radii.dart';
import 'package:waltzjotter/ui/core/theme/text_size.dart';
import 'package:waltzjotter/ui/settings/licences_dialog.dart';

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
    final chrome = AppChrome.of(c);
    // Closes settings first, so the file dialog and its message show on
    // the library.
    VoidCallback closeThen(VoidCallback action) => () {
      Navigator.of(c).pop();
      action();
    };
    return AlertDialog(
      // Grey sheet, white grouped cards: the macOS settings look.
      backgroundColor: chrome.page,
      title: const Text('Settings'),
      // Scrolls on short windows (720 px on the Spin 3).
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _group(c, 'Display', [
              _row(
                c,
                'Appearance',
                _choice(theme, const [
                  ButtonSegment(
                    value: 'system',
                    label: Text('System'),
                    icon: Icon(Icons.brightness_auto_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: 'light',
                    label: Text('Light'),
                    icon: Icon(Icons.light_mode_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: 'dark',
                    label: Text('Dark'),
                    icon: Icon(Icons.dark_mode_outlined, size: 16),
                  ),
                ]),
              ),
              _row(
                c,
                'Page grid',
                _choice(grid, [
                  for (final (value, label) in gridStyles)
                    ButtonSegment(value: value, label: Text(label)),
                ]),
              ),
              _row(
                c,
                'Pen palette',
                _choice(paletteSide, const [
                  ButtonSegment(
                    value: 'left',
                    label: Text('Left'),
                    icon: Icon(Icons.align_horizontal_left, size: 16),
                  ),
                  ButtonSegment(
                    value: 'right',
                    label: Text('Right'),
                    icon: Icon(Icons.align_horizontal_right, size: 16),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 20),
            _group(c, 'Library', [
              _action(
                c,
                Icons.archive_outlined,
                'Back up library',
                closeThen(onBackUp),
              ),
              _action(
                c,
                Icons.unarchive_outlined,
                'Restore from backup',
                closeThen(onRestore),
              ),
              _action(
                c,
                Icons.folder_outlined,
                'Library folder',
                closeThen(onChangeFolder),
                subtitle: libraryFolder,
              ),
              // Placeholder: sync is planned, not built (see
              // docs/HANDOFF.md).
              _action(
                c,
                Icons.cloud_sync_outlined,
                'Sync',
                null,
                subtitle: 'Coming soon',
              ),
            ]),
            const SizedBox(height: 20),
            _group(c, 'About', [
              _aboutHero(c),
              const ListTile(
                shape: RoundedRectangleBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 14),
                title: Text('Your data'),
                subtitle: Text(
                  'Stays on this computer as plain files. No account, no '
                  'tracking.',
                ),
              ),
              ListTile(
                shape: const RoundedRectangleBorder(),
                contentPadding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
                title: const Text('Open-source licences'),
                subtitle: const Text(
                  'Built with Flutter and open-source packages.',
                ),
                trailing: TextButton(
                  key: const Key('about-licences'),
                  onPressed: () => showLicences(c),
                  child: const Text('View', maxLines: 1),
                ),
              ),
            ]),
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

/// A group label above an inset card of [rows], divided by hairlines.
Widget _group(BuildContext context, String label, List<Widget> rows) {
  final chrome = AppChrome.of(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 6),
        child: Text(label, style: Theme.of(context).textTheme.labelLarge),
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          color: chrome.surface,
          borderRadius: BorderRadius.circular(Radii.large),
          border: Border.all(color: chrome.border),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(Radii.large),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(indent: 14, endIndent: 14, color: chrome.border),
                rows[i],
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

/// The About card's head: the mark, name, version, what the app is and
/// whose it is.
Widget _aboutHero(BuildContext context) {
  final chrome = AppChrome.of(context);
  final meta = TextStyle(color: chrome.faint, fontSize: TextSize.meta);
  return Padding(
    key: const Key('about-hero'),
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Image.asset('assets/icons/app_icon.png', width: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appName,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontSize: 20),
                  ),
                  Text(
                    'Version $appVersion',
                    key: const Key('about-version'),
                    maxLines: 1,
                    style: meta,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Handwritten notes on an infinite canvas.',
          style: TextStyle(color: chrome.text),
        ),
        const SizedBox(height: 4),
        Text(
          'Copyright 2026 ramitannn  ·  PolyForm Noncommercial 1.0.0',
          style: meta,
        ),
      ],
    ),
  );
}

/// A setting: its name on the left, its control on the right.
Widget _row(BuildContext context, String title, Widget control) => Padding(
  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
  child: Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            fontSize: TextSize.ui,
            color: AppChrome.of(context).text,
          ),
        ),
      ),
      const SizedBox(width: 12),
      // Shrinks rather than overflows in a narrow window.
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: control,
        ),
      ),
    ],
  ),
);

/// A row that does something when tapped; disabled when [onTap] is null.
Widget _action(
  BuildContext context,
  IconData icon,
  String title,
  VoidCallback? onTap, {
  String? subtitle,
}) {
  final chrome = AppChrome.of(context);
  return ListTile(
    enabled: onTap != null,
    onTap: onTap,
    shape: const RoundedRectangleBorder(),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    leading: Icon(icon, size: 18),
    title: Text(title),
    subtitle: subtitle == null
        ? null
        : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: onTap == null
        ? null
        : Icon(Icons.chevron_right, size: 18, color: chrome.faint),
  );
}

/// One preference as a compact row of segments.
Widget _choice(
  ValueNotifier<String> pref,
  List<ButtonSegment<String>> segments,
) => ValueListenableBuilder(
  valueListenable: pref,
  builder: (context, value, _) => SegmentedButton<String>(
    segments: segments,
    selected: {value},
    showSelectedIcon: false,
    style: const ButtonStyle(visualDensity: VisualDensity.compact),
    onSelectionChanged: (s) => pref.value = s.single,
  ),
);
