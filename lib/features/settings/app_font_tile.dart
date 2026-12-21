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
            title: Text(strings.appFontTilePreviewAppFont),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(file.name),
                const SizedBox(height: MeshbaseSpace.lg),
                Text(
                  strings.appFontTileMeshbaseChatsMeetAt0845,
                  style: TextStyle(
                    fontFamily: family,
                    fontSize: 20,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                Text(strings.appFontTileCheckThatLettersAndNumbersAre),
              ],
            ),
            actionsOverflowButtonSpacing: MeshbaseSpace.md,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(strings.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(strings.appFontTileApplyFont),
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
                  ? strings.appFontTileChooseATextFontWithLatin
                  : strings.appFontTileCouldNotChangeTheAppFont,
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
    final strings = context.messages;
    final custom = widget.model.appFont != null;
    return ListTile(
      leading: const Icon(Icons.font_download_outlined),
      title: Text(strings.appFontTileAppFont),
      subtitle: Text(
        custom
            ? strings.appFontTileCustomTapToReplace
            : strings.appFontTileDefaultChooseATrustedTTF,
      ),
      trailing: custom
          ? IconButton(
              tooltip: strings.appFontTileRestoreDefaultFont,
              onPressed: busy ? null : () => change(true),
              icon: const Icon(Icons.restore),
            )
          : const Icon(Icons.chevron_right),
      enabled: !busy,
      onTap: () => change(false),
    );
  }
}
