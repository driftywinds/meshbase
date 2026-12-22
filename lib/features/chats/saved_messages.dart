import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../core/chat_library.dart';
import '../../core/strings.dart';

/// The route returns text to the composer only when opened in insert mode.
class SavedMessages extends StatefulWidget {
  const SavedMessages({required this.library, this.insert = false, super.key});
  final ChatLibrary library;
  final bool insert;
  @override
  State<SavedMessages> createState() => _SavedMessagesState();
}

class _SavedMessagesState extends State<SavedMessages> {
  final _input = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _write(String text, [String? id]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.library.saveNote(text, id: id);
      if (mounted && id == null && text == _input.text) _input.clear();
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.chatOrganizeError)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.savedCopied)));
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.copyFailedNote)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.savedMessages)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeshbaseSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.savedNotice,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.library,
                  builder: (context, _) {
                    final notes = widget.library.notes;
                    return ListView(
                      padding: const EdgeInsets.only(top: MeshbaseSpace.md),
                      children: [
                        if (notes.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: MeshbaseSpace.xl,
                            ),
                            child: Text(
                              strings.emptySaved,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        for (final entry in notes)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(MeshbaseSpace.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SelectableText(entry.value),
                                  const SizedBox(height: MeshbaseSpace.sm),
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: MeshbaseSpace.sm,
                                    runSpacing: MeshbaseSpace.sm,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        tooltip: strings.deleteNote,
                                        onPressed: _busy
                                            ? null
                                            : () async {
                                                final yes = await showDialog<bool>(
                                                  context: context,
                                                  builder: (dialog) =>
                                                      AlertDialog(
                                                        title: Text(
                                                          strings
                                                              .confirmDeleteNote,
                                                        ),
                                                        actions: [
                                                          TextButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  dialog,
                                                                ),
                                                            child: Text(
                                                              strings
                                                                  .closeAction,
                                                            ),
                                                          ),
                                                          FilledButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  dialog,
                                                                  true,
                                                                ),
                                                            child: Text(
                                                              strings
                                                                  .deleteNote,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                );
                                                if (yes == true && mounted)
                                                  await _write('', entry.key);
                                              },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.copy_outlined),
                                        tooltip: strings.copyAction,
                                        onPressed: () => _copy(entry.value),
                                      ),
                                      if (widget.insert)
                                        TextButton(
                                          onPressed: () => Navigator.pop(
                                            context,
                                            entry.value,
                                          ),
                                          child: Text(strings.insertText),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              Row(
                spacing: MeshbaseSpace.sm,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 3,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(hintText: strings.newNote),
                    ),
                  ),
                  IconButton.filled(
                    icon: const Icon(Icons.bookmark_add_outlined),
                    tooltip: strings.saveNote,
                    onPressed: _busy || _input.text.trim().isEmpty
                        ? null
                        : () => _write(_input.text),
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.sm),
            ],
          ),
        ),
      ),
    );
  }
}
