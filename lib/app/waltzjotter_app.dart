import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/data/services/window_caption.dart';
import 'package:waltzjotter/ui/core/theme/app_chrome.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/core/widgets/title_bar.dart';
import 'package:waltzjotter/ui/library/library_view.dart';

/// Root widget: the library, which opens pages.
class WaltzjotterApp extends StatelessWidget {
  const WaltzjotterApp({
    required this.repository,
    this.customTitleBar = false,
    super.key,
  });

  final LibraryRepository repository;

  /// Draws [TitleBar] above every screen; the native bar is hidden.
  final bool customTitleBar;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: repository.theme,
      builder: (context, theme, _) => MaterialApp(
        title: 'Waltzjotter',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        // 'system' follows the Windows light or dark setting.
        themeMode: ThemeMode.values.asNameMap()[theme] ?? ThemeMode.system,
        // Title bar follows the chrome, including the in-app theme.
        builder: (context, child) {
          unawaited(
            WindowCaption.set(
              AppChrome.of(context).rail.toARGB32(),
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
          );
          if (!customTitleBar) return child!;
          return Column(
            children: [
              const TitleBar(),
              // Nothing below, such as a page transition, paints over it.
              Expanded(child: ClipRect(child: child)),
            ],
          );
        },
        home: LibraryView(repository: repository),
      ),
    );
  }
}
