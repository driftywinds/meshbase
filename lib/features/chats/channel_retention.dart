import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/strings.dart';

String _periodLabel(int days) => days == 0
    ? strings.channelRetentionKeepForever
    : strings.channelRetentionDays(days);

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
  Widget build(BuildContext context) {
    final strings = context.messages;
    return FutureBuilder<int>(
      future: _period,
      builder: (context, snapshot) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(strings.channelRetentionMessageRetention),
        subtitle: Text(
          snapshot.hasError
              ? strings.channelRetentionCouldNotLoadTapToRetry
              : snapshot.hasData
              ? _periodLabel(snapshot.requireData)
              : strings.loading,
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
  }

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
          SnackBar(
            content: Text(strings.channelRetentionCouldNotSaveMessageRetention),
          ),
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
  Widget build(BuildContext context) {
    final strings = context.messages;
    return AlertDialog(
      title: Text(strings.channelRetentionMessageRetention),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.channelRetentionChooseHowLongToKeepMessages),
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
                ? strings.channelRetentionAutomaticDeletionIsOff
                : strings.channelRetentionStartingAtTheNextAppLaunch(days),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.cancelAction),
        ),
        FilledButton(
          onPressed: days == widget.initial
              ? null
              : () => Navigator.pop(context, days),
          child: Text(
            days == 0
                ? strings.channelRetentionTurnOff
                : strings.channelRetentionEnableDeletion,
          ),
        ),
      ],
    );
  }
}
