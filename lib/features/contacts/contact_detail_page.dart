import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/strings.dart';
import '../chats/chat_thread_page.dart';

class ContactDetailPage extends StatelessWidget {
  const ContactDetailPage({
    required this.model,
    required this.contactId,
    super.key,
  });

  final AppModel model;
  final String contactId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final contact = model.contactById(contactId);
        if (contact == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text(Strings.contactsEmptyTitle)),
          );
        }
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(title: Text(contact.name)),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: MeshbaseColors.surfaceRaised,
                      foregroundColor: MeshbaseColors.textPrimary,
                      child: Text(
                        contact.name.trim().isEmpty
                            ? '?'
                            : contact.name.trim()[0].toUpperCase(),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(contact.name, style: theme.textTheme.titleLarge),
                          const SizedBox(height: 2),
                          Text(
                            contact.typeLabel,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: MeshbaseColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _InfoRow(label: Strings.contactType, value: contact.typeLabel),
              _InfoRow(
                label: Strings.lastHeardLabel,
                value: contact.lastAdvert == null
                    ? '—'
                    : _formatDateTime(contact.lastAdvert!),
              ),
              _InfoRow(
                label: Strings.connectionLabel,
                value: contact.pathLabel,
              ),
              if (contact.latE6 != null && contact.lonE6 != null)
                _InfoRow(
                  label: Strings.positionLabel,
                  value:
                      '${(contact.latE6! / 1e6).toStringAsFixed(5)}, '
                      '${(contact.lonE6! / 1e6).toStringAsFixed(5)}',
                ),
              _InfoRow(
                label: Strings.publicKeyLabel,
                value: contact.publicKeyHex,
                trailing: IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  tooltip: Strings.copiedToClipboard,
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: contact.publicKeyHex),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text(Strings.copiedToClipboard)),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FilledButton.icon(
                  onPressed: () => _openThread(context, contact),
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text(Strings.messageAction),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: OutlinedButton.icon(
                  onPressed: () => model.resetPath(contact.id),
                  icon: const Icon(Icons.link_off),
                  label: const Text(Strings.resetPathAction),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: MeshbaseColors.danger,
                  ),
                  onPressed: () => _confirmRemove(context, contact),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text(Strings.removeContactAction),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openThread(BuildContext context, ContactView contact) {
    model.markRead(contact.key);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ChatThreadPage(
          title: contact.name,
          isChannel: false,
          subtitle: contact.pathLabel,
          messages: model.messagesFor(contact.key),
          connected: model.connection == RadioConnection.connected,
          onSend: (String text) => model.sendMessage(contact.key, text),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context, ContactView contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.removeContactConfirmTitle),
        content: const Text(Strings.removeContactConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: MeshbaseColors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.removeAction),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      model.removeContact(contact.id);
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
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
                    color: MeshbaseColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: MeshbaseColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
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
