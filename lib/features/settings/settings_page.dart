import 'package:material_ui/material_ui.dart';

import '../../app/shell/placeholder_page.dart';
import '../../core/strings.dart';

/// Two top tabs arrive with the radio link: `App` and `MeshCore`.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderPage(
      title: Strings.tabSettings,
      headline: Strings.settingsEmptyTitle,
      body: Strings.settingsEmptyBody,
      icon: Icons.settings_outlined,
    );
  }
}
