import 'package:material_ui/material_ui.dart';

import '../core/strings.dart';
import 'shell/home_shell.dart';
import 'theme/meshbase_theme.dart';

/// The application shell. One dark theme only: see ADR-0002.
class MeshbaseApp extends StatelessWidget {
  const MeshbaseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: MeshbaseTheme.dark(),
      darkTheme: MeshbaseTheme.dark(),
      themeMode: ThemeMode.dark,
      home: const HomeShell(),
    );
  }
}
