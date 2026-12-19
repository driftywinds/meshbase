import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../theme/meshbase_theme.dart';

/// Presents hex in groups for scanning only. Clipboard values keep the raw
/// text, without spaces or case changes.
String groupedHexForDisplay(String hex) {
  if (RegExp(r'^[0-9a-fA-F]{2}([0-9a-fA-F]{2})*$').hasMatch(hex)) {
    final groups = <String>[];
    for (var start = 0; start < hex.length; start += 4) {
      groups.add(
        hex.substring(start, start + 4 > hex.length ? hex.length : start + 4),
      );
    }
    return groups.join(' ');
  }
  return hex;
}

/// Copies the unmodified value and confirms it without presenting a fake
/// success if the platform rejects the clipboard write.
Future<void> copyRawValue(BuildContext context, String value) async {
  try {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(Strings.copiedToClipboard)));
  } on Object {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(Strings.copyFailed)));
  }
}

/// A labelled value kept selectable and directly copyable. The optional
/// [caption] identifies where the reading came from without altering it; a
/// missing value is shown as [Strings.notReported], never as a blank field.
class RawValueRow extends StatelessWidget {
  const RawValueRow({
    required this.label,
    required this.value,
    this.caption,
    this.monospace = false,
    super.key,
  });

  final String label;
  final String? value;
  final String? caption;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final raw = value;
    final primary = raw == null || raw.isEmpty;
    final display = raw == null || raw.isEmpty
        ? Strings.notReported
        : monospace
        ? groupedHexForDisplay(raw)
        : raw;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.lg,
        MeshbaseSpace.sm,
        MeshbaseSpace.sm,
        MeshbaseSpace.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Semantics(
                  label: '$label: $display',
                  excludeSemantics: true,
                  child: SelectableText(
                    display,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: primary
                          ? context.palette.textSecondary
                          : context.palette.textPrimary,
                      fontFamily: monospace ? 'monospace' : null,
                      fontSize: monospace ? 13 : null,
                    ),
                  ),
                ),
                if (caption != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    caption!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (raw != null && raw.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.copy, size: 18),
              tooltip: Strings.copyFieldValue(label),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => copyRawValue(context, raw),
            ),
        ],
      ),
    );
  }
}
