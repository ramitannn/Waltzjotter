import 'package:material_ui/material_ui.dart';
import 'package:waltzjotter/data/repositories/library_repository.dart';
import 'package:waltzjotter/ui/core/theme/app_theme.dart';
import 'package:waltzjotter/ui/library/library_view.dart';

/// Root widget: the library, which opens pages.
class WaltzjotterApp extends StatelessWidget {
  const WaltzjotterApp({required this.repository, super.key});

  final LibraryRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Waltzjotter',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Follows the Windows light or dark setting.
      darkTheme: AppTheme.dark(),
      home: LibraryView(repository: repository),
    );
  }
}
