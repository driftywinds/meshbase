import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';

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
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 40, color: MeshbaseColors.textSecondary),
                const SizedBox(height: 16),
                Text(
                  headline,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: MeshbaseColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: MeshbaseColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
