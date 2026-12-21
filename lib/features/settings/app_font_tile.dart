import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/font_validation.dart';
import '../../core/strings.dart';

class AppFontTile extends StatefulWidget {
  const AppFontTile(this.model, {this.pick, super.key});
  final AppModel model;
  final Future<XFile?> Function()? pick;

  @override
  State<AppFontTile> createState() => _AppFontTileState();
}

class _AppFontTileState extends State<AppFontTile> {
  bool busy = false;

  Future<void> change(bool reset) async {
    if (busy) return;
    setState(() => busy = true);
    final model = widget.model;
    try {
      Uint8List? bytes;
      if (!reset) {
        final file = await (widget.pick?.call() ?? openFile());
        if (file == null || !mounted) return;
        if (await file.length() > maxFontBytes) throw const FormatException();
        bytes = await file.readAsBytes();
        final family = await model.fonts.preview(bytes);
        if (!mounted) return;
        final apply = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            scrollable: true,
            title: const Text('Preview app font'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(file.name),
                const SizedBox(height: MeshbaseSpace.lg),
                Text(
                  'Meshbase · Chats\nMeet at 08:45\n0123456789  #public',
                  style: TextStyle(
                    fontFamily: family,
                    fontSize: 20,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                const Text(
                  'Check that letters and numbers are readable. A copy stays on this phone.',
                ),
              ],
            ),
            actionsOverflowButtonSpacing: MeshbaseSpace.md,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text(Strings.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Apply font'),
              ),
            ],
          ),
        );
        if (apply != true || !mounted) return;
      }
      final family = await model.fonts.save(bytes);
      model.setAppFont(family);
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? 'Choose a text font with Latin letters and digits in TTF or OTF format, up to 16 MiB.'
                  : 'Could not change the app font. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final custom = widget.model.appFont != null;
    return ListTile(
      leading: const Icon(Icons.font_download_outlined),
      title: const Text('App font'),
      subtitle: Text(
        custom
            ? 'Custom · Tap to replace'
            : 'Default · Choose a trusted TTF or OTF file',
      ),
      trailing: custom
          ? IconButton(
              tooltip: 'Restore default font',
              onPressed: busy ? null : () => change(true),
              icon: const Icon(Icons.restore),
            )
          : const Icon(Icons.chevron_right),
      enabled: !busy,
      onTap: () => change(false),
    );
  }
}
