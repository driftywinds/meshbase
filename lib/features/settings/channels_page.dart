import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show ChannelInfo, hashtagChannelKey;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/channel_qr.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/secure_display.dart';
import '../../core/strings.dart';
import '../contacts/contact_qr_page.dart';
import 'input_dialog.dart';

/// Manages the radio's channel slots: edit name + 16-byte key, add, clear and
/// send a channel data datagram.
class ChannelsPage extends StatefulWidget {
  const ChannelsPage({
    required this.controller,
    this.scannerBuilder,
    super.key,
  });
  final Widget Function(BuildContext, ValueChanged<String>)? scannerBuilder;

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

  Future<void> _scanChannel() async {
    if (_busy) return;
    final session = _controller.session;
    if (session == null) {
      _snack(strings.disconnected);
      return;
    }
    try {
      var handled = false;
      final imported = await Navigator.of(context).push<ChannelQr>(
        MaterialPageRoute(
          builder: (page) {
            void detected(String raw) {
              if (handled ||
                  !page.mounted ||
                  ModalRoute.of(page)?.isCurrent != true)
                return;
              handled = true;
              final result = ChannelQr.parse(raw);
              Navigator.of(page).pop(result);
              if (result == null) _snack(strings.channelQrInvalid);
            }

            return Scaffold(
              appBar: AppBar(title: AdaptiveTitle(strings.scanChannelQr)),
              body: SafeArea(
                child:
                    widget.scannerBuilder?.call(page, detected) ??
                    MeshQrCamera(onDetected: detected),
              ),
            );
          },
        ),
      );
      if (imported == null || !mounted) return;
      if (!identical(session, _controller.session)) {
        _snack(strings.disconnected);
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(strings.addChannelAction),
          scrollable: true,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                imported.name,
                style: Theme.of(dialog).textTheme.titleMedium,
              ),
              const SizedBox(height: MeshbaseSpace.sm),
              Text(strings.channelQrConfirm),
              if (imported.regionScope?.isNotEmpty == true) ...[
                const SizedBox(height: MeshbaseSpace.sm),
                Text(strings.channelQrScope(imported.regionScope!)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(strings.cancelAction),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(strings.addChannelAction),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      if (!identical(session, _controller.session)) {
        _snack(strings.disconnected);
        return;
      }
      setState(() => _busy = true);
      final slots = await _controller.readChannelSlots();
      if (!mounted) return;
      if (!identical(session, _controller.session)) {
        _snack(strings.disconnected);
        return;
      }
      if (slots.any(
        (s) =>
            s != null &&
            s.name.isNotEmpty &&
            (s.name == imported.name ||
                hexOfBytes(s.secret) == imported.secretHex),
      )) {
        _snack(strings.channelQrDuplicate);
        return;
      }
      final index = slots.indexWhere(
        (slot) => slot != null && slot.name.isEmpty,
      );
      if (index < 0) {
        _snack(
          slots.contains(null)
              ? strings.channelQrUnread
              : strings.noFreeChannel,
        );
        return;
      }
      await _controller.saveChannel(
        index: index,
        name: imported.name,
        secret: parseHexBytes(imported.secretHex, length: 16)!,
        onlyIfEmpty: true,
      );
      _snack(strings.changeApplied);
    } on Object catch (error) {
      _snack(describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit({ChatChannelView? channel}) async {
    if (_busy) return;
    final int index;
    String initialName = '';
    String storedSecretHex = '';
    final editing = channel != null;
    if (editing) {
      index = int.parse(channel.id);
      setState(() => _busy = true);
      try {
        final ChannelInfo info = await _controller.channelInfo(index);
        initialName = info.name;
        storedSecretHex = hexOfBytes(info.secret);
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
        _snack(strings.noFreeChannel);
        return;
      }
      index = free;
    }

    // The key editor never pre-fills a stored secret. Opening an existing
    // channel requires the phone screen-lock check first, and screenshots
    // stay blocked while a stored key can be shown or kept unchanged.
    String? heldSecretHex;
    if (editing && storedSecretHex.isNotEmpty) {
      if (!await SecureDisplay.authenticate(strings.channelKeyLabel)) {
        if (mounted) _snack(strings.screenLockFailed);
        return;
      }
      if (!mounted) return;
      await SecureDisplay.protect();
      if (!mounted) {
        await SecureDisplay.unprotect();
        return;
      }
      heldSecretHex = storedSecretHex;
    }
    final heldKey = heldSecretHex;
    _ChannelEdit? result;
    try {
      result = await showDialog<_ChannelEdit>(
        context: context,
        builder: (BuildContext dialogContext) => _ChannelDialog(
          name: initialName,
          hasStoredSecret: heldKey != null,
          onKeepSecret: heldKey == null
              ? null
              : () async => parseHexBytes(heldKey, length: 16),
          onRevealSecret: heldKey == null
              ? null
              : () async {
                  if (!await SecureDisplay.authenticate(
                    strings.channelKeyLabel,
                  )) {
                    return null;
                  }
                  return heldKey;
                },
        ),
      );
    } finally {
      if (heldKey != null) await SecureDisplay.unprotect();
    }
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _controller.saveChannel(
        index: index,
        name: result.name,
        secret: result.secret,
      );
      _snack(strings.changeApplied);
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
        scrollable: true,
        title: Text(strings.removeChannelConfirmTitle),
        content: Text(strings.removeChannelConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.removeChannelAction),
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
      _snack(strings.changeApplied);
    } on Object catch (error) {
      _snack(describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendData(ChatChannelView channel) async {
    final typeText = await promptText(
      context,
      title: strings.channelDataType,
      initial: '1',
      hint: strings.channelDataTypeHint,
    );
    if (typeText == null || !mounted) return;
    final dataType = int.tryParse(typeText, radix: 16);
    if (dataType == null || dataType < 1 || dataType > 0xFFFF) {
      _snack(strings.invalidValue);
      return;
    }
    final payloadText = await promptText(
      context,
      title: strings.channelDataPayload,
      hint: strings.dataHexHint,
    );
    if (payloadText == null || !mounted) return;
    final payload = parseAnyHexBytes(payloadText);
    if (payload == null || payload.length > 165) {
      _snack(strings.invalidValue);
      return;
    }
    try {
      await _controller.sendChannelData(
        channelIndex: int.parse(channel.id),
        dataType: dataType,
        payload: payload,
      );
      _snack(strings.commandSent);
    } on Object catch (error) {
      _snack(describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: actionAppBar(
        context,
        title: strings.channelsTitle,
        actions: <Widget>[
          const ManualHelpButton(ManualTopic.channels),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: strings.scanChannelQr,
            onPressed: _busy ? null : _scanChannel,
          ),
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
        tooltip: strings.addChannelAction,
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
            return EmptyState(icon: Icons.tag, title: strings.channelsEmpty);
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
                        '${strings.channelSendDataKey} ${channel.hashLabel} · '
                        '${strings.channelSlot(int.parse(channel.id))}',
                        style: TextStyle(color: context.palette.textSecondary),
                      ),
                      onTap: _busy ? null : () => _edit(channel: channel),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: strings.channelSendData,
                            icon: const Icon(Icons.send_outlined),
                            onPressed: _busy ? null : () => _sendData(channel),
                          ),
                          IconButton(
                            tooltip: strings.removeChannelAction,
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
  const _ChannelDialog({
    required this.name,
    required this.hasStoredSecret,
    this.onKeepSecret,
    this.onRevealSecret,
  });

  final String name;

  /// True when editing an existing channel whose key was read (and the
  /// screen-lock check passed). An empty key read from the radio stays an
  /// empty field so the user must supply a key.
  final bool hasStoredSecret;

  /// Returns the screen-lock-protected stored key to keep unchanged; null
  /// when the user did not pass the check.
  final Future<List<int>?> Function()? onKeepSecret;

  /// Re-authenticates the screen lock and returns the stored key for viewing.
  final Future<String?> Function()? onRevealSecret;

  @override
  State<_ChannelDialog> createState() => _ChannelDialogState();
}

class _ChannelDialogState extends State<_ChannelDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.name,
  );
  // The key field always starts empty: a stored secret is never pre-filled
  // in clear text. The user explicitly replaces, generates, derives or keeps
  // the existing key.
  final TextEditingController _secret = TextEditingController();
  String? _nameError;
  String? _keyError;
  bool _replacingKey = false;
  String? _revealedKey;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _showQr() async {
    if (_busy || widget.onRevealSecret == null) return;
    setState(() => _busy = true);
    try {
      final secret = await widget.onRevealSecret!();
      if (!mounted) return;
      final qr = secret == null
          ? null
          : ChannelQr.fromFields(widget.name, secret);
      if (qr == null) {
        setState(
          () => _keyError = secret == null
              ? strings.screenLockFailed
              : strings.invalidChannelKey,
        );
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialog) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: MeshbaseSpace.xl,
            vertical: MeshbaseSpace.lg,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(MeshbaseSpace.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.name,
                    style: Theme.of(dialog).textTheme.titleLarge,
                  ),
                  const SizedBox(height: MeshbaseSpace.md),
                  SizedBox(
                    width: 264,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ContactQrImage(
                        data: qr.encode(),
                        semanticsLabel: strings.shareChannelQr,
                      ),
                    ),
                  ),
                  const SizedBox(height: MeshbaseSpace.md),
                  Text(strings.channelQrWarning, textAlign: TextAlign.center),
                  const SizedBox(height: MeshbaseSpace.sm),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: Text(strings.closeAction),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startReplacing() {
    setState(() {
      _replacingKey = true;
      _keyError = null;
    });
  }

  void _generate() {
    final random = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    _secret.text = hexOfBytes(bytes);
    setState(() {
      _replacingKey = true;
      _keyError = null;
    });
  }

  void _hashtag() {
    final name = _name.text.trim();
    if (!name.startsWith('#') || name.length < 2) {
      setState(() => _nameError = strings.invalidHashtagName);
      return;
    }
    _secret.text = hexOfBytes(hashtagChannelKey(name));
    setState(() {
      _nameError = null;
      _keyError = null;
      _replacingKey = true;
    });
  }

  Future<void> _revealStored() async {
    if (_busy || widget.onRevealSecret == null) return;
    setState(() => _busy = true);
    final revealed = await widget.onRevealSecret!();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _revealedKey = revealed;
      if (revealed == null) _keyError = strings.screenLockFailed;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    // CMD_SET_CHANNEL pads a 32-byte UTF-8 name field (Commands.setChannel;
    // same byte check as setAdvertName's 31-byte field), so count UTF-8 bytes
    // rather than UTF-16 code units.
    final nameInvalid = name.isEmpty || utf8.encode(name).length > 32;
    final typingKey = _replacingKey || !widget.hasStoredSecret;
    final keyInvalid = typingKey
        ? parseHexBytes(_secret.text, length: 16) == null
        : widget.onKeepSecret == null;
    if (nameInvalid || keyInvalid) {
      setState(() {
        if (nameInvalid) _nameError = strings.invalidChannelName;
        if (keyInvalid) _keyError = strings.invalidChannelKey;
      });
      return;
    }
    setState(() => _busy = true);
    List<int>? key;
    try {
      key = typingKey
          ? parseHexBytes(_secret.text, length: 16)
          : await widget.onKeepSecret!();
    } on Object {
      key = null;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (key == null) {
      setState(() => _keyError = strings.invalidChannelKey);
      return;
    }
    // The firmware refuses an all-zero key for a named channel (it would be
    // the public hashtag key); Commands.setChannel checks the same rule.
    if (key.every((int b) => b == 0)) {
      setState(() => _keyError = strings.invalidChannelKey);
      return;
    }
    Navigator.of(context).pop(_ChannelEdit(name, key));
  }

  /// The key editor. An existing channel shows a hidden placeholder with
  /// explicit Replace key / Generate key actions; the hex field itself always
  /// starts empty and is obscured, never learned by the keyboard and
  /// excluded from autofill. Revealing the stored key re-authenticates the
  /// screen lock and shows the radio's key in a read-only text row.
  Widget _keyField() {
    final keepingExisting = widget.hasStoredSecret && !_replacingKey;
    if (keepingExisting) {
      final revealed = _revealedKey;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  revealed == null
                      ? strings.channelKeyStoredHint
                      : _formatSpacedHex(revealed),
                  key: const ValueKey<String>('channel-key-status'),
                ),
              ),
              if (revealed == null)
                TextButton(
                  key: const ValueKey<String>('channel-key-reveal'),
                  onPressed: _busy ? null : _revealStored,
                  child: Text(strings.revealAction),
                ),
            ],
          ),
          if (_keyError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_keyError!),
            ),
        ],
      );
    }
    return TextField(
      key: const ValueKey<String>('channel-key-field'),
      controller: _secret,
      enabled: !_busy,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      enableIMEPersonalizedLearning: false,
      autofillHints: const <String>[],
      decoration: InputDecoration(
        hintText: strings.channelKeyHint,
        errorText: _keyError,
      ),
      onChanged: (_) {
        if (_keyError != null) setState(() => _keyError = null);
      },
    );
  }

  String _formatSpacedHex(String hex) {
    final bytes = parseHexBytes(hex, length: 16);
    if (bytes == null) return '';
    return hexOfBytes(bytes)
        .replaceAllMapped(
          RegExp(r'.{8}'),
          (Match match) => '${match.group(0)} ',
        )
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return AlertDialog(
      title: Text(strings.channelEditTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              key: const ValueKey<String>('channel-name-field'),
              controller: _name,
              autofocus: true,
              enabled: !_busy,
              decoration: InputDecoration(
                hintText: strings.channelNameHint,
                errorText: _nameError,
              ),
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            _keyField(),
            const SizedBox(height: MeshbaseSpace.md),
            Wrap(
              spacing: MeshbaseSpace.sm,
              runSpacing: MeshbaseSpace.sm,
              alignment: WrapAlignment.end,
              children: <Widget>[
                if (widget.hasStoredSecret && !_replacingKey)
                  TextButton.icon(
                    onPressed: _busy ? null : _showQr,
                    icon: const Icon(Icons.qr_code),
                    label: Text(strings.shareChannelQr),
                  ),
                if (widget.hasStoredSecret && !_replacingKey)
                  TextButton(
                    key: const ValueKey<String>('channel-key-replace'),
                    onPressed: _busy ? null : _startReplacing,
                    child: Text(strings.replaceChannelKeyAction),
                  ),
                TextButton(
                  onPressed: _busy ? null : _generate,
                  child: Text(strings.generateKeyAction),
                ),
                TextButton(
                  onPressed: _busy ? null : _hashtag,
                  child: Text(strings.hashtagKeyAction),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(strings.cancelAction),
        ),
        TextButton(
          onPressed: _busy ? null : _save,
          child: Text(strings.saveAction),
        ),
      ],
    );
  }
}
