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
    this.visibleLabel = true,
    super.key,
  });

  final String label;
  final String? value;
  final String? caption;
  final bool monospace;
  final bool visibleLabel;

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
                if (visibleLabel) ...<Widget>[
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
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

/// One labelled raw result that can be copied independently of the transcript.
@immutable
class ResultField {
  const ResultField({required this.label, required this.value, this.caption});

  final String label;
  final String value;
  final String? caption;
}

/// Presents a tool reply as selectable text with an explicit copy all action
/// and, when structured, copy buttons per field. Formatting for the sheet is
/// display-only; every clipboard value is the transcript or raw field text.
Future<void> showResultSheet(
  BuildContext context, {
  required String title,
  required String transcript,
  List<ResultField> fields = const <ResultField>[],
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext sheetContext) =>
        ResultSheet(title: title, transcript: transcript, fields: fields),
  );
}

class ResultSheet extends StatelessWidget {
  const ResultSheet({
    required this.title,
    required this.transcript,
    this.fields = const <ResultField>[],
    super.key,
  });

  final String title;
  final String transcript;
  final List<ResultField> fields;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final copyAll = transcript.trim().isEmpty
        ? Strings.notReported
        : transcript;
    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.gutter,
                MeshbaseSpace.md,
                MeshbaseSpace.sm,
                MeshbaseSpace.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                  IconButton(
                    tooltip: Strings.closeAction,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (fields.isNotEmpty)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(
                    MeshbaseSpace.gutter,
                    0,
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.sm,
                  ),
                  children: <Widget>[
                    for (final field in fields)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: MeshbaseSpace.xs,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(field.label, style: secondary),
                                ),
                                TextButton.icon(
                                  key: ValueKey<String>(
                                    'result-copy-${field.label}',
                                  ),
                                  onPressed: () =>
                                      copyRawValue(context, field.value),
                                  icon: const Icon(Icons.copy, size: 16),
                                  label: Text(
                                    Strings.copyFieldValue(field.label),
                                  ),
                                ),
                              ],
                            ),
                            RawValueRow(
                              label: field.label,
                              value: field.value,
                              caption: field.caption,
                              visibleLabel: false,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  0,
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.md,
                ),
                child: SelectableText(
                  transcript.trim().isEmpty ? Strings.notReported : transcript,
                  key: const ValueKey<String>('result-transcript'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.gutter,
                MeshbaseSpace.xs,
                MeshbaseSpace.gutter,
                MeshbaseSpace.md,
              ),
              child: Wrap(
                spacing: MeshbaseSpace.sm,
                runSpacing: MeshbaseSpace.xs,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  OutlinedButton.icon(
                    key: const ValueKey<String>('result-copy-all'),
                    onPressed: () => copyRawValue(context, copyAll),
                    icon: const Icon(Icons.copy),
                    label: const Text(Strings.copyAllAction),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
