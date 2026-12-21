import 'package:material_ui/material_ui.dart';

import '../theme/meshbase_theme.dart';

/// Keeps confirmation actions reachable when labels wrap or a keyboard opens.
class MeshAlertDialog extends StatelessWidget {
  const MeshAlertDialog({
    required this.title,
    required this.actions,
    required this.content,
    super.key,
  });

  final Widget title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height =
        media.size.height - media.viewInsets.vertical - media.padding.vertical;
    // In a very short window a stacked action bar alone can fill the dialog.
    // Let the whole form scroll in that case, including its actions.
    const actionStep = MeshbaseTarget.minSize + MeshbaseSpace.md;
    final inline =
        height < 3 * MeshbaseTarget.minSize + actions.length * actionStep;
    return AlertDialog(
      title: title,
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      scrollable: true,
      content: inline
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MeshbaseSpace.lg,
              children: [
                content,
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: MeshbaseSpace.sm,
                  overflowSpacing: MeshbaseSpace.md,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: actions,
                ),
              ],
            )
          : content,
      actionsOverflowButtonSpacing: MeshbaseSpace.md,
      actions: inline ? null : actions,
    );
  }
}
