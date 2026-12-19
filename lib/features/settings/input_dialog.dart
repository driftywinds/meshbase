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
  bool obscureText = false,
  bool enableSuggestions = true,
  bool autocorrect = true,
  String? Function(String value)? validator,
}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => _PromptDialog(
      title: title,
      hint: hint,
      initial: initial,
      helper: helper,
      keyboardType: keyboardType,
      obscureText: obscureText,
      enableSuggestions: enableSuggestions,
      autocorrect: autocorrect,
      validator: validator,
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
    this.obscureText = false,
    this.enableSuggestions = true,
    this.autocorrect = true,
    this.validator,
  });

  final String title;
  final String initial;
  final String? hint;
  final String? helper;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool enableSuggestions;
  final bool autocorrect;
  final String? Function(String value)? validator;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final TextEditingController _field = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      // The helper/error text under the field may wrap to several lines;
      // scrolling keeps the prompt usable with the keyboard up or at large
      // text scales instead of overflowing.
      scrollable: true,
      content: TextField(
        controller: _field,
        autofocus: true,
        keyboardType: widget.keyboardType,
        obscureText: widget.obscureText,
        enableSuggestions: widget.enableSuggestions,
        autocorrect: widget.autocorrect,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          hintText: widget.hint,
          helperText: widget.helper,
          errorText: _error,
          // App display policy: these prompts show the whole range hint or
          // validator message, wrapping up to six lines before ellipsis. The
          // theme sets the same defaults; repeating them here keeps the shared
          // prompt correct if it is ever shown without that theme.
          helperMaxLines: 6,
          errorMaxLines: 6,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Strings.cancelAction),
        ),
        TextButton(onPressed: _submit, child: const Text(Strings.saveAction)),
      ],
    );
  }

  void _submit() {
    final text = _field.text.trim();
    final error = widget.validator?.call(text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(text);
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

/// Builds a dialog validator from a rule that returns null when accepted:
/// any refusal is shown as [Strings.invalidValue] beside the field and keeps
/// the dialog open so the draft is not lost.
String? Function(String value) fieldValidator(
  String? Function(String value) rule,
) =>
    (String value) => rule(value) == null ? null : Strings.invalidValue;

/// Range hint plus the value the radio currently holds, e.g.
/// `MHz, 150.000–2500.000 · now 867.200`.
String unitHelper({
  required String unit,
  required String range,
  required String current,
}) => '$unit, $range · now $current';

/// MHz range exactly as the firmware bounds in `Commands.setRadioParams`
/// (`MyMesh.cpp:1415-1450`): 150000..2500000 kHz.
bool frequencyMhzInRange(double mhz) =>
    mhz.isFinite && mhz >= 150 && mhz <= 2500;

/// kHz range exactly as the firmware bounds in `Commands.setRadioParams`
/// (`MyMesh.cpp:1415-1450`): 7000..500000 Hz.
bool bandwidthKhzInRange(double khz) => khz.isFinite && khz >= 7 && khz <= 500;

/// Rounds a validated MHz value to the kHz integer on the wire, the same
/// conversion the old prompt used (`(mhz * 1000).round()`).
int frequencyMhzToKhz(double mhz) => (mhz * 1000).round();

/// Rounds a validated kHz value to the Hz integer on the wire (`Commands
/// .setRadioParams` carries bandwidth in Hz).
int bandwidthKhzToHz(double khz) => (khz * 1000).round();
