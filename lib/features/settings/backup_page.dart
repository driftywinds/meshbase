import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/backup_file.dart';
import '../../core/backup_store.dart';
import '../../core/document_save.dart';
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
    title: confirm ? 'Repeat passphrase' : 'Backup passphrase',
    helper: 'Use at least 12 characters. Keep this passphrase safe.',
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    validator: (v) =>
        v.length < 12 || v.length > 512 ? 'Use 12 to 512 characters' : null,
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
          feedback = 'Passphrases didn’t match. No file was saved.';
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
          feedback = 'Encrypted backup saved.';
      } else {
        final data = await BackupFile.open(bytes, pass);
        if (!mounted) return;
        if (data['radio'] != widget.owner) {
          feedback = 'This backup belongs to a different radio.';
          return;
        }
        final included = selected
            .where((s) => data.containsKey(s.name))
            .toSet();
        if (included.isEmpty) {
          feedback = 'No selected sections in this backup.';
          return;
        }
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Restore on this phone?'),
            scrollable: true,
            content: Text(
              [
                'Existing entries take priority. Sensors with local readings are skipped. Restored messages won’t be sent. Contacts go to your local directory.',
                '',
                for (final s in included) '• ${s.label}',
              ].join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Restore'),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
        await widget.backups.restore(widget.owner, data, included);
        feedback = 'Restored. Close and reopen Meshbase to reload your history and preferences.';
      }
    } on Object {
      feedback = restore
          ? 'Couldn’t restore. Check the file, size and passphrase.'
          : 'Couldn’t save the backup. Check storage or select fewer sections.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Backup and restore')),
    body: ListView(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
      children: [
        const Padding(
          padding: EdgeInsets.all(MeshbaseSpace.gutter),
          child: Text(
            'Create an encrypted file for this radio or restore selected sections from a trusted Meshbase backup. Files up to 32 MiB. Lost passphrases cannot be recovered.',
          ),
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
        const Padding(
          padding: EdgeInsets.all(MeshbaseSpace.gutter),
          child: Text(
            'Excludes CLI transcripts, radio credentials, private keys, channel configuration, offline maps and coverage logs. Chat text, drafts and notes may contain sensitive information.',
          ),
        ),
        if (busy)
          const LinearProgressIndicator(semanticsLabel: 'Processing backup'),
        if (feedback != null)
          Semantics(liveRegion: true, child: StatusBanner(text: feedback!)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeshbaseSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: busy || selected.isEmpty ? null : () => run(false),
                icon: const Icon(Icons.save_alt),
                label: const Text('Create encrypted backup'),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              OutlinedButton.icon(
                onPressed: busy || selected.isEmpty ? null : () => run(true),
                icon: const Icon(Icons.restore),
                label: const Text('Restore from file'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
