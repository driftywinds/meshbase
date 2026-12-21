import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../theme/meshbase_theme.dart';

/// Groups a hex string in blocks of eight so it wraps predictably.
String groupHex(String hex, {int group = 8}) {
  final out = StringBuffer();
  for (var i = 0; i < hex.length; i++) {
    if (i > 0 && i % group == 0) out.write(' ');
    out.write(hex[i]);
  }
  return out.toString();
}

/// Copies a secret and clears the clipboard after thirty seconds.
abstract final class SensitiveClipboard {
  static Timer? _clearTimer;

  static Future<void> copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _clearTimer?.cancel();
    _clearTimer = Timer(const Duration(seconds: 30), () {
      unawaited(Clipboard.setData(const ClipboardData(text: '')));
    });
  }
}

/// A masked hex secret: hidden until the user taps Reveal, grouped for
/// reading, and copyable only once revealed. The clipboard clears itself.
class SensitiveHex extends StatefulWidget {
  const SensitiveHex({required this.hex, super.key});

  final String hex;

  @override
  State<SensitiveHex> createState() => _SensitiveHexState();
}

class _SensitiveHexState extends State<SensitiveHex> {
  bool _revealed = false;

  Future<void> _copy() async {
    await SensitiveClipboard.copy(widget.hex);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.copiedClearsIn)));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final masked = groupHex(widget.hex.replaceAll(RegExp('[0-9a-fA-F]'), '•'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SelectableText(
          _revealed ? groupHex(widget.hex) : masked,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            color: context.palette.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: MeshbaseSpace.xs,
          children: <Widget>[
            TextButton(
              onPressed: () => setState(() => _revealed = !_revealed),
              child: Text(
                _revealed ? strings.hideAction : strings.revealAction,
              ),
            ),
            if (_revealed)
              TextButton(
                onPressed: () => unawaited(_copy()),
                child: Text(strings.copyAction),
              ),
          ],
        ),
      ],
    );
  }
}
