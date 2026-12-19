import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart'
    show maxFrameSize, parseCayenneLpp;

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/result_sheet.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../contacts/telemetry_format.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.advancedToolsTitle)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
        children: <Widget>[
          const StatusBanner(
            text: Strings.advancedToolsNote,
            icon: Icons.shield_outlined,
          ),
          const SizedBox(height: MeshbaseSpace.md),
          MeshCard(
            children: <Widget>[
              _ToolTile(
                icon: Icons.draw_outlined,
                title: Strings.signDataAction,
                onTap: () => _sign(context),
              ),
              _ToolTile(
                icon: Icons.sensors,
                title: Strings.selfTelemetryAction,
                onTap: () => _selfTelemetry(context),
              ),
            ],
          ),
          const SizedBox(height: MeshbaseSpace.sm),
          MeshCard(
            children: <Widget>[
              _ToolTile(
                icon: Icons.data_object,
                title: Strings.rawDataAction,
                onTap: () => _rawData(context),
              ),
              _ToolTile(
                icon: Icons.raw_on,
                title: Strings.rawPacketAction,
                onTap: () => _rawPacket(context),
              ),
              _ToolTile(
                icon: Icons.settings_ethernet,
                title: Strings.controlDataAction,
                onTap: () => _controlData(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _sign(BuildContext context) async {
    final text = await promptText(
      context,
      title: Strings.signDataAction,
      hint: Strings.signDataHint,
    );
    if (text == null || !context.mounted) return;
    final data = parseAnyHexBytes(text);
    if (data == null) {
      _snack(context, Strings.invalidValue);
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
            '${Strings.signResultTitle} · '
            '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
        transcript:
            '${Strings.signatureLabel}: $signatureHex\n'
            '${Strings.publicKeyLabel}: ${publicKey ?? Strings.notReported}',
        fields: <ResultField>[
          ResultField(
            label: Strings.signatureLabel,
            value: signatureHex,
            caption: Strings.signatureCaption,
          ),
          if (publicKey != null)
            ResultField(label: Strings.publicKeyLabel, value: publicKey),
        ],
      );
    });
  }

  Future<void> _rawData(BuildContext context) async {
    final pathText = await promptText(
      context,
      title: Strings.rawDataAction,
      hint: Strings.pathHexOptionalHint,
    );
    if (pathText == null || !context.mounted) return;
    final path = pathText.isEmpty ? <int>[] : parseAnyHexBytes(pathText);
    if (path == null) {
      _snack(context, Strings.invalidValue);
      return;
    }
    final sizeText = await promptText(
      context,
      title: Strings.pathHashSizeLabel,
      hint: Strings.hashSizeHint,
      initial: '1',
      keyboardType: TextInputType.number,
    );
    if (sizeText == null || !context.mounted) return;
    final hashSize = int.tryParse(sizeText);
    if (hashSize == null || hashSize < 1 || hashSize > 3) {
      _snack(context, Strings.invalidValue);
      return;
    }
    if (path.length % hashSize != 0 || path.length > 64) {
      _snack(context, Strings.invalidValue);
      return;
    }
    final payloadText = await promptText(
      context,
      title: Strings.rawDataAction,
      hint: Strings.dataHexHint,
    );
    if (payloadText == null || !context.mounted) return;
    final payload = parseAnyHexBytes(payloadText);
    if (payload == null || payload.length < 4) {
      _snack(context, Strings.invalidValue);
      return;
    }
    final count = path.length ~/ hashSize;
    final encoded = ((hashSize - 1) << 6) | count;
    if (encoded == 0xFF || 2 + path.length + payload.length > maxFrameSize) {
      _snack(context, Strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      await controller.sendRawData(
        pathLenEncoded: encoded,
        path: path,
        payload: payload,
      );
      if (context.mounted) _snack(context, Strings.commandSent);
    });
  }

  Future<void> _rawPacket(BuildContext context) async {
    final priorityText = await promptText(
      context,
      title: Strings.rawPacketAction,
      hint: Strings.priorityHint,
      initial: '0',
      keyboardType: TextInputType.number,
    );
    if (priorityText == null || !context.mounted) return;
    final priority = int.tryParse(priorityText);
    if (priority == null || priority < 0 || priority > 255) {
      _snack(context, Strings.invalidValue);
      return;
    }
    final packetText = await promptText(
      context,
      title: Strings.rawPacketAction,
      hint: Strings.rawPacketHint,
    );
    if (packetText == null || !context.mounted) return;
    final packet = parseAnyHexBytes(packetText);
    if (packet == null ||
        packet.length < 2 ||
        packet.length > maxFrameSize - 2) {
      _snack(context, Strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      await controller.sendRawPacket(priority: priority, packet: packet);
      if (context.mounted) _snack(context, Strings.commandSent);
    });
  }

  Future<void> _controlData(BuildContext context) async {
    final text = await promptText(
      context,
      title: Strings.controlDataAction,
      hint: Strings.controlPayloadHint,
    );
    if (text == null || !context.mounted) return;
    final payload = parseAnyHexBytes(text);
    if (payload == null ||
        payload.isEmpty ||
        payload.length > maxFrameSize - 1) {
      _snack(context, Strings.invalidValue);
      return;
    }
    if (payload.first & 0x80 == 0) {
      _snack(context, Strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      await controller.sendControlData(payload);
      if (context.mounted) _snack(context, Strings.commandSent);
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
        body = lines.isEmpty ? Strings.selfTelemetryEmpty : lines.join('\n');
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
            '$deviceName · ${Strings.selfTelemetryTitle} · '
            '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
        transcript: body,
      );
    } on TimeoutException {
      if (context.mounted) _snack(context, Strings.noResponse);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    } finally {
      unawaited(subscription.cancel());
    }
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
