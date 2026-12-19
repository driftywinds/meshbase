import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show ChannelInfo, hashtagChannelKey;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'input_dialog.dart';

/// Manages the radio's channel slots: edit name + 16-byte key, add, clear and
/// send a channel data datagram.
class ChannelsPage extends StatefulWidget {
  const ChannelsPage({required this.controller, super.key});

  final RadioController controller;

  @override
  State<ChannelsPage> createState() => _ChannelsPageState();
}

class _ChannelsPageState extends State<ChannelsPage> {
  bool _busy = false;

  RadioController get _controller => widget.controller;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit({ChatChannelView? channel}) async {
    if (_busy) return;
    final int index;
    String initialName = '';
    String initialSecret = '';
    if (channel != null) {
      index = int.parse(channel.id);
      setState(() => _busy = true);
      try {
        final ChannelInfo info = await _controller.channelInfo(index);
        initialName = info.name;
        initialSecret = hexOfBytes(info.secret);
      } on Object catch (error) {
        if (mounted) {
          setState(() => _busy = false);
          _snack(describeError(error));
        }
        return;
      }
      if (!mounted) return;
      setState(() => _busy = false);
    } else {
      final used = _controller.model.channels
          .map((ChatChannelView c) => int.tryParse(c.id) ?? -1)
          .where((int i) => i >= 0)
          .toSet();
      final slots = _controller.model.device?.channelSlots ?? 0;
      final free = List<int>.generate(
        slots,
        (int i) => i,
      ).firstWhere((int i) => !used.contains(i), orElse: () => -1);
      if (free < 0) {
        _snack(Strings.noFreeChannel);
        return;
      }
      index = free;
    }

    final result = await showDialog<_ChannelEdit>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _ChannelDialog(name: initialName, secretHex: initialSecret),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _controller.saveChannel(
        index: index,
        name: result.name,
        secret: result.secret,
      );
      _snack(Strings.changeApplied);
    } on Object catch (error) {
      _snack(describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(ChatChannelView channel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.removeChannelConfirmTitle),
        content: const Text(Strings.removeChannelConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.removeChannelAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      // Deleting a channel is SET_CHANNEL with an empty name and a zero key
      // (docs/companion_protocol.md "Channel Lifecycle").
      await _controller.saveChannel(
        index: int.parse(channel.id),
        name: '',
        secret: List<int>.filled(16, 0),
      );
      _snack(Strings.changeApplied);
    } on Object catch (error) {
      _snack(describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendData(ChatChannelView channel) async {
    final typeText = await promptText(
      context,
      title: Strings.channelDataType,
      initial: '1',
      hint: Strings.channelDataTypeHint,
    );
    if (typeText == null || !mounted) return;
    final dataType = int.tryParse(typeText, radix: 16);
    if (dataType == null || dataType < 1 || dataType > 0xFFFF) {
      _snack(Strings.invalidValue);
      return;
    }
    final payloadText = await promptText(
      context,
      title: Strings.channelDataPayload,
      hint: Strings.dataHexHint,
    );
    if (payloadText == null || !mounted) return;
    final payload = parseAnyHexBytes(payloadText);
    if (payload == null || payload.length > 165) {
      _snack(Strings.invalidValue);
      return;
    }
    try {
      await _controller.sendChannelData(
        channelIndex: int.parse(channel.id),
        dataType: dataType,
        payload: payload,
      );
      _snack(Strings.commandSent);
    } on Object catch (error) {
      _snack(describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.channelsTitle),
        actions: <Widget>[
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: Strings.addChannelAction,
        onPressed: _busy ? null : () => _edit(),
        child: const Icon(Icons.add),
      ),
      body: ListenableBuilder(
        listenable: _controller.model,
        builder: (BuildContext context, Widget? _) {
          final channels = List<ChatChannelView>.of(_controller.model.channels)
            ..sort((ChatChannelView a, ChatChannelView b) {
              final ai = int.tryParse(a.id) ?? 0;
              final bi = int.tryParse(b.id) ?? 0;
              return ai.compareTo(bi);
            });
          if (channels.isEmpty) {
            return const EmptyState(
              icon: Icons.tag,
              title: Strings.channelsEmpty,
            );
          }
          return ListView(
            padding: const EdgeInsets.only(top: MeshbaseSpace.md, bottom: 88),
            children: <Widget>[
              MeshCard(
                children: <Widget>[
                  for (final channel in channels)
                    ListTile(
                      leading: MeshAvatar(seed: channel.name, icon: Icons.tag),
                      title: Text(channel.name),
                      subtitle: Text(
                        '${Strings.channelSendDataKey} ${channel.hashLabel} · '
                        '${Strings.channelSlot(int.parse(channel.id))}',
                        style: TextStyle(color: context.palette.textSecondary),
                      ),
                      onTap: _busy ? null : () => _edit(channel: channel),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: Strings.channelSendData,
                            icon: const Icon(Icons.send_outlined),
                            onPressed: _busy ? null : () => _sendData(channel),
                          ),
                          IconButton(
                            tooltip: Strings.removeChannelAction,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _busy ? null : () => _remove(channel),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ChannelEdit {
  const _ChannelEdit(this.name, this.secret);

  final String name;
  final List<int> secret;
}

class _ChannelDialog extends StatefulWidget {
  const _ChannelDialog({required this.name, required this.secretHex});

  final String name;
  final String secretHex;

  @override
  State<_ChannelDialog> createState() => _ChannelDialogState();
}

class _ChannelDialogState extends State<_ChannelDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  late final TextEditingController _secret = TextEditingController(
    text: widget.secretHex,
  );
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _secret.dispose();
    super.dispose();
  }

  void _generate() {
    final random = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    _secret.text = hexOfBytes(bytes);
  }

  void _hashtag() {
    final name = _name.text.trim();
    if (!name.startsWith('#') || name.length < 2) {
      setState(() => _error = Strings.invalidHashtagName);
      return;
    }
    _secret.text = hexOfBytes(hashtagChannelKey(name));
    setState(() => _error = null);
  }

  void _save() {
    final name = _name.text.trim();
    final key = parseHexBytes(_secret.text, length: 16);
    // CMD_SET_CHANNEL pads a 32-byte UTF-8 name field (Commands.setChannel;
    // same byte check as setAdvertName's 31-byte field), so count UTF-8 bytes
    // rather than UTF-16 code units.
    if (name.isEmpty || utf8.encode(name).length > 32) {
      setState(() => _error = Strings.invalidChannelName);
      return;
    }
    if (key == null) {
      setState(() => _error = Strings.invalidChannelKey);
      return;
    }
    Navigator.of(context).pop(_ChannelEdit(name, key));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(Strings.channelEditTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: Strings.channelNameHint,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _secret,
            decoration: InputDecoration(
              hintText: Strings.channelKeyHint,
              errorText: _error,
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: _generate,
                child: const Text(Strings.generateKeyAction),
              ),
              TextButton(
                onPressed: _hashtag,
                child: const Text(Strings.hashtagKeyAction),
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Strings.cancelAction),
        ),
        TextButton(onPressed: _save, child: const Text(Strings.saveAction)),
      ],
    );
  }
}
