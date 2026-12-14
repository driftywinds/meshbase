import 'package:material_ui/material_ui.dart';

import '../../app/shell/placeholder_page.dart';
import '../../core/strings.dart';

/// Deliberately a placeholder in v1.0: the map is out of scope for this
/// destination and gets its own effort later.
class MapPage extends StatelessWidget {
  const MapPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderPage(
      title: Strings.tabMap,
      headline: Strings.mapPlaceholderTitle,
      body: Strings.mapPlaceholderBody,
      icon: Icons.map_outlined,
    );
  }
}
