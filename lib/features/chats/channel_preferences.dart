import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/channel_notifications.dart';
import '../../core/strings.dart';
import '../settings/message_filters_page.dart';
import 'channel_retention.dart';

/// Local options remain available offline without fetching a channel secret.
class ChannelPreferences extends StatelessWidget {
  const ChannelPreferences({
    super.key,
    required this.model,
    required this.store,
    required this.channel,
    required this.setMode,
  });
  final AppModel model;
  final AppStore store;
  final ChatChannelView channel;
  final Future<void> Function(ChannelNotificationMode) setMode;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(Strings.channelSettings)),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final current = model.channelById(channel.id);
          if (current == null ||
              current.hash != channel.hash ||
              current.name != channel.name) {
            return const Center(
              child: Text('This channel has changed. Reopen it from Chats.'),
            );
          }
          final theme = Theme.of(context);
          final mode = model.notificationModeFor(channel.key);
          return ListView(
            padding: const EdgeInsets.all(MeshbaseSpace.gutter),
            children: [
              Text(current.name, style: theme.textTheme.titleLarge),
              const SizedBox(height: MeshbaseSpace.xl),
              Text(
                Strings.channelNotificationsTitle,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: MeshbaseSpace.sm),
              Text(
                Strings.channelNotificationsNote,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: MeshbaseSpace.md),
              Wrap(
                spacing: MeshbaseSpace.sm,
                runSpacing: MeshbaseSpace.xs,
                children: [
                  for (final entry in const {
                    ChannelNotificationMode.all: Strings.notificationModeAll,
                    ChannelNotificationMode.mentionsOnly:
                        Strings.notificationModeMentions,
                    ChannelNotificationMode.muted:
                        Strings.notificationModeMuted,
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: mode == entry.key,
                      onSelected: (selected) async {
                        if (!selected) return;
                        try {
                          await setMode(entry.key);
                        } on Object {
                          if (context.mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not save channel notifications',
                                ),
                              ),
                            );
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.lg),
              const Divider(),
              ChannelRetentionTile(store: store, channel: current),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Message filters'),
                subtitle: const Text(
                  'Manage hidden messages and blocked names across all channels.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MessageFiltersPage(store: store, model: model),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
