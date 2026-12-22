import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/result_sheet.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
import '../../core/heard_node.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'contact_detail_page.dart';

/// Details for an unsaved heard snapshot. It deliberately offers only the
/// actions that are truthful without a radio contact: copy the public key and,
/// when the snapshot is complete, the radio is connected and confirms the
/// write, add the node to the radio's contacts. There is no chat, telemetry or
/// path discovery here: the radio does not know this node.
class HeardDetailPage extends StatefulWidget {
  const HeardDetailPage({
    required this.model,
    required this.publicKeyHex,
    this.controller,
    super.key,
  });

  final AppModel model;
  final String publicKeyHex;
  final RadioController? controller;

  @override
  State<HeardDetailPage> createState() => _HeardDetailPageState();
}

class _HeardDetailPageState extends State<HeardDetailPage> {
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final node = widget.model.heardNodeFor(widget.publicKeyHex);
        if (node == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.hearing_disabled,
              title: strings.heardUnavailableTitle,
              body: strings.heardUnavailableBody,
            ),
          );
        }
        final theme = Theme.of(context);
        final connected =
            widget.model.connection == RadioConnection.connected &&
            widget.controller != null;
        final contact = widget.model.contactByPublicKey(node.publicKeyHex);
        final secondary = theme.textTheme.bodySmall?.copyWith(
          color: context.palette.textSecondary,
        );
        return Scaffold(
          appBar: AppBar(
            title: AdaptiveTitle(node.displayName),
            actions: const [ManualHelpButton(ManualTopic.heard)],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.xl,
                  MeshbaseSpace.lg,
                  MeshbaseSpace.xl,
                  MeshbaseSpace.lg,
                ),
                child: Column(
                  children: <Widget>[
                    MeshAvatar(
                      seed: node.displayName,
                      size: 72,
                      icon: _typeIcon(node.type),
                    ),
                    const SizedBox(height: MeshbaseSpace.md),
                    Text(
                      node.displayName,
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: MeshbaseSpace.sm),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: MeshbaseSpace.sm,
                      runSpacing: MeshbaseSpace.xs,
                      children: <Widget>[
                        MeshChip(label: node.typeLabel),
                        if (node.appObserved)
                          MeshChip(
                            label: strings.heardAppObserved,
                            icon: Icons.hearing,
                            color: context.palette.onAccentContainer,
                            background: context.palette.accentContainer,
                          ),
                        if (node.radioRetained)
                          MeshChip(
                            label: strings.heardRadioRetained,
                            icon: Icons.contacts_outlined,
                          ),
                        MeshChip(
                          label: contact != null
                              ? strings.heardInContacts
                              : strings.heardNotInContacts,
                          icon: contact != null
                              ? Icons.check
                              : Icons.person_add_alt,
                        ),
                      ],
                    ),
                    const SizedBox(height: MeshbaseSpace.sm),
                    Text(
                      '${node.lastHeardAgeLabel} · '
                      '${node.lastHeardSourceLabel}',
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              if (contact == null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MeshbaseSpace.gutter,
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(
                      Radius.circular(MeshbaseRadius.lg),
                    ),
                    child: StatusBanner(
                      text: strings.heardUnsavedNote,
                      icon: Icons.info_outline,
                    ),
                  ),
                ),
              SectionHeader(strings.heardDetailsSection),
              MeshCard(
                children: <Widget>[
                  _InfoRow(label: strings.contactType, value: node.typeLabel),
                  _InfoRow(
                    label: strings.lastHeardLabel,
                    value:
                        '${node.lastHeardAgeLabel} · '
                        '${node.lastHeardSourceLabel}',
                  ),
                  _InfoRow(
                    label: strings.heardAdvertTimeLabel,
                    value: node.advertTime == null
                        ? '—'
                        : _formatDateTime(node.advertTime!),
                  ),
                  _InfoRow(
                    label: strings.heardLastmodLabel,
                    value: node.lastmodTime == null
                        ? '—'
                        : _formatDateTime(node.lastmodTime!),
                  ),
                  _InfoRow(
                    label: strings.heardFirstRecordedLabel,
                    value: _formatDateTime(node.firstObservedTime),
                  ),
                  _InfoRow(
                    label: strings.heardLastObservedLabel,
                    value: node.appObserved
                        ? _formatDateTime(node.lastObservedTime)
                        : strings.heardNeverObserved,
                  ),
                  RawValueRow(
                    label: strings.publicKeyLabel,
                    value: node.publicKeyHex,
                    monospace: true,
                    caption: strings.heardPublicKeyCaption,
                  ),
                  RawValueRow(
                    label: strings.heardPositionLabel,
                    value: node.locationLabel,
                    caption: node.hasPosition
                        ? strings.heardPositionCaption
                        : null,
                  ),
                  RawValueRow(
                    label: strings.heardContactRouteLabel,
                    value: !node.hasSnapshot
                        ? null
                        : node.pathUnknown || node.hopCount == 0
                        ? node.routeLabel
                        : node.outPathHex.isEmpty
                        ? null
                        : strings.heardDetailByteHashes(
                            node.routeLabel,
                            node.pathHashSize,
                          ),
                    caption: node.radioRetained
                        ? strings.heardRouteCaption
                        : null,
                  ),
                  RawValueRow(
                    label: strings.heardInboundPathLabel,
                    value: node.inboundPathLabel,
                    monospace: true,
                    caption: node.hasInboundPath
                        ? strings.pathBytesCaption
                        : strings.heardInboundPathUnknown,
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.lg),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MeshbaseSpace.gutter,
                ),
                child: OutlinedButton.icon(
                  key: const ValueKey<String>('heard-copy-pubkey'),
                  onPressed: () => _copyPubkey(node),
                  icon: const Icon(Icons.copy),
                  label: Text(strings.heardCopyPubkeyAction),
                ),
              ),
              if (contact != null) ...<Widget>[
                const SizedBox(height: MeshbaseSpace.md),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MeshbaseSpace.gutter,
                  ),
                  child: FilledButton.icon(
                    key: const ValueKey<String>('heard-open-contact'),
                    onPressed: () => _openContact(context, contact),
                    icon: const Icon(Icons.person_outline),
                    label: Text(strings.heardOpenContactAction),
                  ),
                ),
              ] else if (node.canAddToContacts) ...<Widget>[
                const SizedBox(height: MeshbaseSpace.md),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MeshbaseSpace.gutter,
                  ),
                  child: FilledButton.icon(
                    key: const ValueKey<String>('heard-add-contact'),
                    onPressed: connected && !_adding ? () => _add(node) : null,
                    icon: _adding
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.person_add),
                    label: Text(strings.heardAddToContactsAction),
                  ),
                ),
                if (!connected)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      MeshbaseSpace.gutter,
                      MeshbaseSpace.sm,
                      MeshbaseSpace.gutter,
                      0,
                    ),
                    child: Text(
                      strings.heardAddNeedsRadio,
                      textAlign: TextAlign.center,
                      style: secondary,
                    ),
                  ),
              ] else
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MeshbaseSpace.gutter,
                    MeshbaseSpace.sm,
                    MeshbaseSpace.gutter,
                    0,
                  ),
                  child: Text(
                    strings.heardAddUnavailable,
                    textAlign: TextAlign.center,
                    style: secondary,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  IconData? _typeIcon(ContactType type) => switch (type) {
    ContactType.repeater => Icons.cell_tower,
    ContactType.roomServer => Icons.forum_outlined,
    ContactType.sensor => Icons.sensors,
    ContactType.chat || ContactType.unknown => null,
  };

  void _copyPubkey(HeardNode node) {
    Clipboard.setData(ClipboardData(text: node.publicKeyHex));
    _snack(strings.copiedToClipboard);
  }

  void _openContact(BuildContext context, ContactView contact) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactDetailPage(
          model: widget.model,
          contactId: contact.id,
          controller: widget.controller,
        ),
      ),
    );
  }

  Future<void> _add(HeardNode node) async {
    final controller = widget.controller;
    if (controller == null ||
        _adding ||
        widget.model.connection != RadioConnection.connected) {
      return;
    }
    setState(() => _adding = true);
    try {
      final added = await controller.addHeardNodeToContacts(node);
      if (!mounted) return;
      if (added) {
        // Only a contact the radio reports back after the write counts.
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _adding = false);
      _snack(strings.heardAddFailed);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _adding = false);
      _snack(describeError(error));
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.lg,
        MeshbaseSpace.md,
        MeshbaseSpace.lg,
        MeshbaseSpace.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDateTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}
