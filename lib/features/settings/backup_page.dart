import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/backup_file.dart';
import '../../core/backup_store.dart';
import '../../core/document_save.dart';
import '../../core/strings.dart';
import 'input_dialog.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({required this.owner, required this.backups, super.key});
  final String owner;
  final BackupStore backups;
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final selected = BackupSection.values.toSet();
  bool busy = false;
  String? feedback;
  Future<String?> password(bool confirm) => promptText(
    context,
    title: confirm
        ? strings.backupRepeatPassphrase
        : strings.backupBackupPassphrase,
    helper: strings.backupUseAtLeast12CharactersKeep,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    validator: (v) => v.length < 12 || v.length > 512
        ? strings.backupUse12To512Characters
        : null,
  );

  Future<void> run(bool restore) async {
    if (busy || selected.isEmpty) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      Uint8List? bytes;
      if (restore) {
        final file = await openFile();
        if (file == null || !mounted) return;
        if (await file.length() > BackupFile.limit)
          throw const FormatException();
        bytes = await file.readAsBytes();
        if (!mounted) return;
      }
      final pass = await password(false);
      if (pass == null || !mounted) return;
      if (bytes == null) {
        final again = await password(true);
        if (again == null || !mounted) return;
        if (pass != again) {
          feedback = strings.backupPassphrasesDidnTMatchNoFileWas;
          return;
        }
        final data = await widget.backups.export(widget.owner, selected);
        final encrypted = await BackupFile.seal(data, pass);
        if (!mounted) return;
        if (await saveDocument(
          'meshbase-${DateTime.now().millisecondsSinceEpoch}.mbak',
          encrypted,
          'application/octet-stream',
        ))
          feedback = strings.backupEncryptedBackupSaved;
      } else {
        final data = await BackupFile.open(bytes, pass);
        if (!mounted) return;
        if (data['radio'] != widget.owner) {
          feedback = strings.backupThisBackupBelongsToADifferent;
          return;
        }
        final included = selected
            .where((s) => data.containsKey(s.name))
            .toSet();
        if (included.isEmpty) {
          feedback = strings.backupNoSelectedSectionsInThisBackup;
          return;
        }
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(strings.backupRestoreOnThisPhone),
            scrollable: true,
            content: Text(
              [
                strings.backupExistingEntriesTakePrioritySensorsWith,
                '',
                for (final s in included) '• ${s.label}',
              ].join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(strings.cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(strings.directoryRestore),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
        await widget.backups.restore(widget.owner, data, included);
        feedback = strings.backupRestoredCloseAndReopenMeshbaseTo;
      }
    } on Object {
      feedback = restore
          ? strings.backupCouldnTRestoreCheckTheFileSize
          : strings.backupCouldnTSaveTheBackupCheckStorage;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.backupBackupAndRestore),
        actions: const [ManualHelpButton(ManualTopic.backups)],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.all(MeshbaseSpace.gutter),
            child: Text(strings.backupCreateAnEncryptedFileForThis),
          ),
          MeshCard(
            children: [
              for (final s in BackupSection.values)
                CheckboxListTile(
                  title: Text(s.label),
                  value: selected.contains(s),
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          if (value == true) {
                            selected.add(s);
                          } else {
                            selected.remove(s);
                          }
                        }),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(MeshbaseSpace.gutter),
            child: Text(
              strings.backupExcludesCLITranscriptsRadioCredentialsPrivate,
            ),
          ),
          if (busy)
            LinearProgressIndicator(
              semanticsLabel: strings.backupProcessingBackup,
            ),
          if (feedback != null)
            Semantics(liveRegion: true, child: StatusBanner(text: feedback!)),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MeshbaseSpace.gutter,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: busy || selected.isEmpty ? null : () => run(false),
                  icon: const Icon(Icons.save_alt),
                  label: Text(strings.backupCreateEncryptedBackup),
                ),
                const SizedBox(height: MeshbaseSpace.md),
                OutlinedButton.icon(
                  onPressed: busy || selected.isEmpty ? null : () => run(true),
                  icon: const Icon(Icons.restore),
                  label: Text(strings.backupRestoreFromFile),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
