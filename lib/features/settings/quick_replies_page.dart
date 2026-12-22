import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../core/chat_library.dart';
import '../../core/strings.dart';

class QuickRepliesPage extends StatefulWidget {
  const QuickRepliesPage({required this.library, super.key});
  final ChatLibrary library;
  @override
  State<QuickRepliesPage> createState() => _QuickRepliesPageState();
}

class _QuickRepliesPageState extends State<QuickRepliesPage> {
  late final _fields = [
    for (final text in widget.library.templates)
      TextEditingController(text: text),
  ];
  bool _busy = false;
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.library.setTemplates([
        for (final field in _fields) field.text.trim(),
      ]);
      if (mounted) Navigator.pop(context);
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.chatOrganizeError)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.templateTitle)),
      body: SafeArea(
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(MeshbaseSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.templateHint,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                for (final (i, field) in _fields.indexed)
                  Padding(
                    key: ObjectKey(field),
                    padding: const EdgeInsets.only(bottom: MeshbaseSpace.lg),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: field,
                            enabled: !_busy,
                            minLines: 1,
                            maxLines: 4,
                            decoration: InputDecoration(
                              labelText: strings.templateNumber(i + 1),
                            ),
                            validator: (text) =>
                                text == null || text.trim().isEmpty
                                ? strings.emptyTemplate
                                : null,
                          ),
                        ),
                        IconButton(
                          tooltip: strings.removeTemplate,
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: _busy
                              ? null
                              : () => setState(
                                  () => _fields.removeAt(i).dispose(),
                                ),
                        ),
                      ],
                    ),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(strings.addTemplate),
                  onPressed: _busy
                      ? null
                      : () => setState(
                          () => _fields.add(TextEditingController()),
                        ),
                ),
                const SizedBox(height: MeshbaseSpace.md),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          for (final field in _fields) {
                            field.dispose();
                          }
                          _fields
                            ..clear()
                            ..addAll(
                              strings.quickReplies.map(
                                (text) => TextEditingController(text: text),
                              ),
                            );
                        }),
                  child: Text(strings.resetTemplates),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(MeshbaseSpace.gutter),
        child: FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(strings.saveTemplates),
        ),
      ),
    );
  }
}
