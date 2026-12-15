import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';

/// A one-field prompt used by the radio settings and tool pages.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? hint,
  String initial = '',
  String? helper,
  TextInputType? keyboardType,
}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => _PromptDialog(
      title: title,
      hint: hint,
      initial: initial,
      helper: helper,
      keyboardType: keyboardType,
    ),
  );
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.initial,
    this.hint,
    this.helper,
    this.keyboardType,
  });

  final String title;
  final String initial;
  final String? hint;
  final String? helper;
  final TextInputType? keyboardType;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final TextEditingController _field = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _field,
        autofocus: true,
        keyboardType: widget.keyboardType,
        decoration: InputDecoration(
          hintText: widget.hint,
          helperText: widget.helper,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Strings.cancelAction),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_field.text.trim()),
          child: const Text(Strings.saveAction),
        ),
      ],
    );
  }
}

/// Parses hex text into bytes, returning null when it is not valid hex or is
/// not exactly [length] bytes.
List<int>? parseHexBytes(String text, {required int length}) {
  final clean = text.replaceAll(RegExp(r'\s+'), '');
  if (clean.length != length * 2) return null;
  final bytes = <int>[];
  for (var i = 0; i < clean.length; i += 2) {
    final value = int.tryParse(clean.substring(i, i + 2), radix: 16);
    if (value == null) return null;
    bytes.add(value);
  }
  return bytes;
}

/// Parses any non-empty even-length hex string.
List<int>? parseAnyHexBytes(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), '');
  if (clean.isEmpty || clean.length.isOdd) return null;
  final bytes = <int>[];
  for (var i = 0; i < clean.length; i += 2) {
    final value = int.tryParse(clean.substring(i, i + 2), radix: 16);
    if (value == null) return null;
    bytes.add(value);
  }
  return bytes;
}

String hexOfBytes(List<int> bytes) =>
    bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

String hexOrDash(String hex) => hex.isEmpty ? '—' : hex;
