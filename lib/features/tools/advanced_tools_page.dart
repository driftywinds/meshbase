import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show Commands, Frame, maxFrameSize, parseCayenneLpp;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/result_sheet.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../contacts/telemetry_format.dart';
import '../contacts/telemetry_history_page.dart';
import '../settings/input_dialog.dart';

/// Raw protocol tools: signing, raw data, raw packet injection, control data
/// and self telemetry. Every input is validated against the firmware limits
/// before anything is sent.
class AdvancedToolsPage extends StatelessWidget {
  const AdvancedToolsPage({required this.controller, super.key});

  final RadioController controller;

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _guard(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.advancedToolsTitle)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
        children: <Widget>[
          StatusBanner(
            text: strings.advancedToolsNote,
            icon: Icons.shield_outlined,
          ),
          const SizedBox(height: MeshbaseSpace.md),
          MeshCard(
            children: <Widget>[
              _ToolTile(
                icon: Icons.draw_outlined,
                title: strings.signDataAction,
                onTap: () => _sign(context),
              ),
              _ToolTile(
                icon: Icons.sensors,
                title: strings.selfTelemetryAction,
                onTap: () => _selfTelemetry(context),
              ),
              if (controller.store != null && controller.model.device != null)
                _ToolTile(
                  icon: Icons.show_chart,
                  title: strings.telemetryHistory,
                  onTap: () {
                    final device = controller.model.device;
                    if (device == null) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TelemetryHistoryPage(
                          store: controller.store!,
                          radio: device.publicKeyHex,
                          node: device.publicKeyHex,
                          name: device.nodeName.isEmpty
                              ? device.name
                              : device.nodeName,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: MeshbaseSpace.sm),
          MeshCard(
            children: <Widget>[
              _ToolTile(
                icon: Icons.data_object,
                title: strings.rawDataAction,
                onTap: () => _rawData(context),
              ),
              _ToolTile(
                icon: Icons.raw_on,
                title: strings.rawPacketAction,
                onTap: () => _rawPacket(context),
              ),
              _ToolTile(
                icon: Icons.settings_ethernet,
                title: strings.controlDataAction,
                onTap: () => _controlData(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _sign(BuildContext context) async {
    final text = await promptHexField(
      context,
      title: strings.signDataAction,
      hint: strings.signDataHint,
      helper: strings.advancedToolsDataBytes,
      minBytes: 1,
      extraValidator: (clean) =>
          _encodedFrameError((bytes) => Commands.signData(bytes), clean),
    );
    if (text == null || !context.mounted) return;
    final data = parseAnyHexBytes(text);
    if (data == null ||
        _encodedFrameError(
              (bytes) => Commands.signData(bytes),
              cleanHexOf(text),
            ) !=
            null) {
      _snack(context, strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      final signature = await controller.sign(data);
      if (!context.mounted) return;
      final signatureHex = hexOf(signature);
      final publicKey = controller.model.device?.publicKeyHex;
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      await showResultSheet(
        context,
        title:
            '${strings.signResultTitle} · '
            '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
        transcript:
            '${strings.signatureLabel}: $signatureHex\n'
            '${strings.publicKeyLabel}: ${publicKey ?? strings.notReported}',
        fields: <ResultField>[
          ResultField(
            label: strings.signatureLabel,
            value: signatureHex,
            caption: strings.signatureCaption,
          ),
          if (publicKey != null)
            ResultField(label: strings.publicKeyLabel, value: publicKey),
        ],
      );
    });
  }

  Future<void> _rawData(BuildContext context, {String initialPath = ''}) async {
    final pathText = await promptHexField(
      context,
      title: strings.rawDataAction,
      hint: strings.pathHexOptionalHint,
      helper: strings.pathBytesLabel,
      initial: initialPath,
      minBytes: 0,
      maxBytes: 64,
    );
    if (pathText == null || !context.mounted) return;
    final path = pathText.isEmpty ? <int>[] : parseAnyHexBytes(pathText)!;
    final sizeText = await promptText(
      context,
      title: strings.pathHashSizeLabel,
      hint: strings.hashSizeHint,
      initial: '1',
      keyboardType: TextInputType.number,
      validator: (String value) {
        final hashSize = int.tryParse(value.trim());
        if (hashSize == null || hashSize < 1 || hashSize > 3) {
          return strings.hashSizeHint;
        }
        if (path.isNotEmpty && path.length % hashSize != 0) {
          return strings.hexPathNotMultiple(path.length, hashSize);
        }
        return null;
      },
    );
    if (sizeText == null || !context.mounted) return;
    final hashSize = int.parse(sizeText.trim());
    final count = path.length ~/ hashSize;
    final encoded = ((hashSize - 1) << 6) | count;
    final maxPayload = maxFrameSize - 2 - path.length;
    final payloadText = await promptHexField(
      context,
      title: strings.rawDataAction,
      hint: strings.dataHexHint,
      helper: strings.advancedToolsPayloadBytes,
      minBytes: 4,
      maxBytes: maxPayload,
    );
    if (payloadText == null || !context.mounted) return;
    final payload = parseAnyHexBytes(payloadText);
    if (payload == null) {
      _snack(context, strings.invalidValue);
      return;
    }
    // Protocol check: the radio's frame builder enforces the same limits and
    // exact path length for the encoded hop count.
    try {
      Commands.sendRawData(
        pathLenEncoded: encoded,
        path: path,
        payload: payload,
      );
    } on ArgumentError catch (error) {
      _snack(context, '${error.message}');
      return;
    }
    await _guard(context, () async {
      await controller.sendRawData(
        pathLenEncoded: encoded,
        path: path,
        payload: payload,
      );
      if (context.mounted) _snack(context, strings.commandSent);
    });
  }

  Future<void> _rawPacket(BuildContext context) async {
    final priorityText = await promptText(
      context,
      title: strings.rawPacketAction,
      hint: strings.priorityHint,
      initial: '0',
      keyboardType: TextInputType.number,
    );
    if (priorityText == null || !context.mounted) return;
    final priority = int.tryParse(priorityText);
    if (priority == null || priority < 0 || priority > 255) {
      _snack(context, strings.invalidValue);
      return;
    }
    final packetText = await promptHexField(
      context,
      title: strings.rawPacketAction,
      hint: strings.rawPacketHint,
      helper: strings.advancedToolsPacketBytes,
      minBytes: 2,
      maxBytes: maxFrameSize - 2,
      extraValidator: (clean) => _encodedFrameError(
        (bytes) => Commands.sendRawPacket(priority: priority, packet: bytes),
        clean,
      ),
    );
    if (packetText == null || !context.mounted) return;
    final packet = parseAnyHexBytes(packetText);
    if (packet == null ||
        _encodedFrameError(
              (bytes) =>
                  Commands.sendRawPacket(priority: priority, packet: bytes),
              cleanHexOf(packetText),
            ) !=
            null) {
      _snack(context, strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      await controller.sendRawPacket(priority: priority, packet: packet);
      if (context.mounted) _snack(context, strings.commandSent);
    });
  }

  Future<void> _controlData(BuildContext context) async {
    final text = await promptHexField(
      context,
      title: strings.controlDataAction,
      hint: strings.controlPayloadHint,
      helper: strings.advancedToolsPayloadBytes,
      minBytes: 1,
      maxBytes: maxFrameSize - 1,
      extraValidator: (clean) {
        try {
          Commands.sendControlData(parseAnyHexBytes(clean) ?? const <int>[]);
          return null;
        } on ArgumentError {
          return strings.hexControlFirstByteBit7;
        }
      },
    );
    if (text == null || !context.mounted) return;
    final payload = parseAnyHexBytes(text);
    if (payload == null) {
      _snack(context, strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      await controller.sendControlData(payload);
      if (context.mounted) _snack(context, strings.commandSent);
    });
  }

  Future<void> _selfTelemetry(BuildContext context) async {
    final device = controller.model.device;
    if (device == null) return;
    final prefix = device.publicKeyPrefix;
    final completer = Completer<TelemetryReceived>();
    late StreamSubscription<RadioEvent> subscription;
    subscription = controller.events.listen((RadioEvent event) {
      if (event is TelemetryReceived &&
          hexOf(event.response.pubkeyPrefix) == prefix &&
          !completer.isCompleted) {
        completer.complete(event);
      }
    });
    try {
      await controller.requestSelfTelemetry();
      final event = await completer.future.timeout(const Duration(seconds: 5));
      if (!context.mounted) return;
      String body;
      try {
        final lines = telemetryLines(parseCayenneLpp(event.response.data));
        body = lines.isEmpty ? strings.selfTelemetryEmpty : lines.join('\n');
      } on FormatException {
        body = hexOrDash(hexOf(event.response.data));
      }
      final deviceName = device.name.trim().isEmpty
          ? device.publicKeyPrefix
          : device.name.trim();
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      await showResultSheet(
        context,
        title:
            '$deviceName · ${strings.selfTelemetryTitle} · '
            '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
        transcript: body,
      );
    } on TimeoutException {
      if (context.mounted) _snack(context, strings.noResponse);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    } finally {
      unawaited(subscription.cancel());
    }
  }
}

/// The final encoded-wire validation shared by the raw-packet prompts. It
/// enforces `Frame`'s [maxFrameSize] limit after the builder's own checks.
String? _encodedFrameError(
  Frame Function(List<int> bytes) build,
  String clean,
) {
  try {
    final bytes = parseAnyHexBytes(clean) ?? const <int>[];
    final frame = build(bytes);
    if (frame.payload.length + 1 > maxFrameSize) {
      throw ArgumentError(
        strings.advancedToolsAHostFrameIsAtMost(maxFrameSize),
      );
    }
    frame.encode();
    return null;
  } on ArgumentError catch (error) {
    return '${error.message}';
  } on StateError catch (error) {
    return error.message.toString();
  }
}

/// Validates a raw hex field against its exact/range byte budget and returns a
/// field-specific message, or null when valid.
///
/// The first non-hex nibble is reported at its 1-based byte position
/// (`Byte 37 is not hex`). An odd digit count, and a byte count outside the
/// field's bounds, get their own messages. [cleanHexOf] strips whitespace and
/// validates; on success the result is the compact hex text.
String? validateRawHexField(
  String text, {
  int minBytes = 0,
  int? maxBytes,
  int? exactlyBytes,
}) {
  final clean = text.replaceAll(RegExp(r'\s+'), '');
  for (var i = 0; i < clean.length; i++) {
    if (!_isHexDigit(clean.codeUnitAt(i))) {
      return strings.hexByteNotHex(i ~/ 2 + 1);
    }
  }
  if (clean.length.isOdd) return strings.hexNeedWholeBytes;
  final bytes = clean.length ~/ 2;
  if (exactlyBytes != null && bytes != exactlyBytes) {
    return strings.hexNeedExactly(exactlyBytes, bytes);
  }
  if (bytes < minBytes) return strings.hexNeedAtLeast(minBytes, bytes);
  if (maxBytes != null && bytes > maxBytes) {
    return strings.hexNeedAtMost(maxBytes, bytes);
  }
  return null;
}

bool _isHexDigit(int unit) =>
    (unit >= 0x30 && unit <= 0x39) ||
    (unit >= 0x41 && unit <= 0x46) ||
    (unit >= 0x61 && unit <= 0x66);

/// Strips whitespace from a raw hex field; valid only after
/// [validateRawHexField] returned null.
String cleanHexOf(String text) => text.replaceAll(RegExp(r'\s+'), '');

/// A raw-hex prompt that shows a running byte count, reports field-specific
/// errors and stays open (keeping the typed draft) until the value validates
/// or the user cancels.
Future<String?> promptHexField(
  BuildContext context, {
  required String title,
  required String hint,
  required String helper,
  int minBytes = 0,
  int? maxBytes,
  int? exactlyBytes,
  String initial = '',
  String? Function(String clean)? extraValidator,
}) {
  return showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => _HexPromptDialog(
      title: title,
      hint: hint,
      helper: helper,
      minBytes: minBytes,
      maxBytes: maxBytes,
      exactlyBytes: exactlyBytes,
      initial: initial,
      extraValidator: extraValidator,
    ),
  );
}

class _HexPromptDialog extends StatefulWidget {
  const _HexPromptDialog({
    required this.title,
    required this.hint,
    required this.helper,
    required this.minBytes,
    required this.maxBytes,
    required this.exactlyBytes,
    required this.initial,
    required this.extraValidator,
  });

  final String title;
  final String hint;
  final String helper;
  final int minBytes;
  final int? maxBytes;
  final int? exactlyBytes;
  final String initial;
  final String? Function(String clean)? extraValidator;

  @override
  State<_HexPromptDialog> createState() => _HexPromptDialogState();
}

class _HexPromptDialogState extends State<_HexPromptDialog> {
  late final TextEditingController _field = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  String? _validate() {
    final clean = cleanHexOf(_field.text);
    final error = validateRawHexField(
      _field.text,
      minBytes: widget.minBytes,
      maxBytes: widget.maxBytes,
      exactlyBytes: widget.exactlyBytes,
    );
    if (error != null) return error;
    return widget.extraValidator?.call(clean);
  }

  void _submit() {
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_field.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final clean = cleanHexOf(_field.text);
    final bytes = clean.length ~/ 2;
    final countLabel = strings.hexBytesCount(bytes);
    return AlertDialog(
      scrollable: true,
      actionsOverflowButtonSpacing: MeshbaseSpace.md,
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey<String>('raw-hex-field'),
        controller: _field,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) => setState(() {
          _error = null;
        }),
        style: const TextStyle(fontFamily: 'monospace'),
        decoration: InputDecoration(
          hintText: widget.hint,
          helperText: '${widget.helper} · $countLabel',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancelAction),
        ),
        TextButton(
          key: const ValueKey<String>('raw-hex-save'),
          onPressed: _submit,
          child: Text(strings.saveAction),
        ),
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
