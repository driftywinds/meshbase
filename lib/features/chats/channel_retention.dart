import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/app_store.dart';

String _periodLabel(int days) => days == 0 ? 'Keep forever' : '$days days';

class ChannelRetentionTile extends StatefulWidget {
  const ChannelRetentionTile({
    required this.store,
    required this.channel,
    super.key,
  });
  final AppStore store;
  final ChatChannelView channel;
  @override
  State<ChannelRetentionTile> createState() => _ChannelRetentionTileState();
}

class _ChannelRetentionTileState extends State<ChannelRetentionTile> {
  late Future<int> _period = widget.store.channelRetention(widget.channel);

  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
    future: _period,
    builder: (context, snapshot) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Message retention'),
      subtitle: Text(
        snapshot.hasError
            ? 'Could not load. Tap to retry.'
            : snapshot.hasData
            ? _periodLabel(snapshot.requireData)
            : 'Loading…',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: snapshot.hasError
          ? () => setState(() {
              _period = widget.store.channelRetention(widget.channel);
            })
          : snapshot.hasData
          ? () => _edit(snapshot.requireData)
          : null,
    ),
  );

  Future<void> _edit(int current) async {
    final chosen = await showDialog<int>(
      context: context,
      builder: (_) => ChannelRetentionDialog(initial: current),
    );
    if (!mounted || chosen == null || chosen == current) return;
    try {
      await widget.store.setChannelRetention(widget.channel, chosen);
      if (mounted)
        setState(() {
          _period = Future.value(chosen);
        });
    } on Object {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save message retention.')),
        );
    }
  }
}

class ChannelRetentionDialog extends StatefulWidget {
  const ChannelRetentionDialog({required this.initial, super.key});
  final int initial;
  @override
  State<ChannelRetentionDialog> createState() => _ChannelRetentionDialogState();
}

class _ChannelRetentionDialogState extends State<ChannelRetentionDialog> {
  late int days = widget.initial;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Message retention'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Choose how long to keep messages from this channel on this phone.',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final period in AppStore.channelPeriods)
              ChoiceChip(
                label: Text(_periodLabel(period)),
                selected: days == period,
                onSelected: (_) => setState(() => days = period),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          days == 0
              ? 'Automatic deletion is off.'
              : 'Starting at the next app launch or radio sync, messages older than $days days will be permanently deleted, including unread, hidden and restored messages. Starred messages and active sends are kept.',
        ),
      ],
    ),
    actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: days == widget.initial
            ? null
            : () => Navigator.pop(context, days),
        child: Text(days == 0 ? 'Turn off' : 'Enable deletion'),
      ),
    ],
  );
}
