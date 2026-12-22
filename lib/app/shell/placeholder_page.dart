import 'package:material_ui/material_ui.dart';

import '../widgets/adaptive_title.dart';
import '../widgets/mesh_widgets.dart';

/// A screen that states plainly what is not here yet.
///
/// Used for the empty tabs and for the v1.0 map placeholder: no half-built
/// lists, so there is nothing to unlearn when the real screen lands.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    required this.title,
    required this.headline,
    required this.body,
    required this.icon,
    super.key,
  });

  final String title;
  final String headline;
  final String body;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(title)),
      body: EmptyState(icon: icon, title: headline, body: body),
    );
  }
}
