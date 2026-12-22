import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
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
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.channelSettings),
        actions: const [ManualHelpButton(ManualTopic.channels)],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: model,
          builder: (context, _) {
            final current = model.channelById(channel.id);
            if (current == null ||
                current.hash != channel.hash ||
                current.name != channel.name) {
              return Center(
                child: Text(
                  strings.channelPreferencesThisChannelHasChangedReopenIt,
                ),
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
                  strings.channelNotificationsTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: MeshbaseSpace.sm),
                Text(
                  strings.channelNotificationsNote,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: MeshbaseSpace.md),
                Wrap(
                  spacing: MeshbaseSpace.sm,
                  runSpacing: MeshbaseSpace.xs,
                  children: [
                    for (final entry in {
                      ChannelNotificationMode.all: strings.notificationModeAll,
                      ChannelNotificationMode.mentionsOnly:
                          strings.notificationModeMentions,
                      ChannelNotificationMode.muted:
                          strings.notificationModeMuted,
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
                                SnackBar(
                                  content: Text(
                                    strings
                                        .channelPreferencesCouldNotSaveChannelNotifications,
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
                  title: Text(strings.channelPreferencesMessageFilters),
                  subtitle: Text(
                    strings
                        .channelPreferencesManageHiddenMessagesAndBlockedNames,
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
}
