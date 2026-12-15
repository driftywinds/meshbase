import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
import '../tools/advanced_tools_page.dart';
import '../tools/cli_console_page.dart';
import '../tools/custom_vars_page.dart';
import '../tools/stats_page.dart';
import 'channels_page.dart';
import 'input_dialog.dart';
import 'radio_settings_page.dart';

/// Two top tabs: `App` and `MeshCore`.
class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  static const String appVersion = '0.10.0';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(Strings.tabSettings),
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: Strings.appTab),
              Tab(text: Strings.meshCoreTab),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            const _AppTab(),
            _MeshCoreTab(model: model, controller: controller),
          ],
        ),
      ),
    );
  }
}

class _AppTab extends StatelessWidget {
  const _AppTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: <Widget>[
        const _SectionHeader(Strings.sectionAppearance),
        const ListTile(
          leading: Icon(Icons.dark_mode_outlined),
          title: Text(Strings.themeLabel),
          trailing: Text(
            Strings.themeDark,
            style: TextStyle(color: MeshbaseColors.textSecondary),
          ),
        ),
        const _SectionHeader(Strings.sectionAbout),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text(Strings.versionLabel),
          trailing: Text(
            SettingsPage.appVersion,
            style: TextStyle(color: MeshbaseColors.textSecondary),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text(Strings.licencesLabel),
          onTap: () => showLicensePage(
            context: context,
            applicationName: Strings.appName,
            applicationVersion: SettingsPage.appVersion,
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            Strings.aboutBody,
            style: TextStyle(color: MeshbaseColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _MeshCoreTab extends StatelessWidget {
  const _MeshCoreTab({required this.model, this.controller});

  final AppModel model;
  final RadioController? controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final device = model.device;
        final connected = model.connection == RadioConnection.connected;
        return ListView(
          children: <Widget>[
            if (device == null)
              const _SectionNote(Strings.settingsEmptyBody)
            else if (!connected)
              const _SectionNote(Strings.radioDisconnectedBar),
            if (controller != null && connected && device != null)
              ListTile(
                leading: const Icon(Icons.bluetooth_connected),
                title: Text(Strings.connectedTo(device.name)),
                subtitle: Text(device.firmware),
                trailing: TextButton(
                  onPressed: () => unawaited(controller!.disconnect()),
                  child: const Text(Strings.disconnectAction),
                ),
              )
            else if (controller != null)
              ListTile(
                leading: const Icon(Icons.bluetooth),
                title: const Text(Strings.connectRadio),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        ConnectPage(controller: controller!),
                  ),
                ),
              ),
            if (device != null) ...<Widget>[
              const _SectionHeader(Strings.sectionDevice),
              _ValueRow(label: Strings.deviceLabel, value: device.name),
              _ValueRow(label: Strings.firmwareLabel, value: device.firmware),
              _ValueRow(label: Strings.nodeNameLabel, value: device.nodeName),
              _ValueRow(
                label: Strings.publicKeyLabel,
                value: device.publicKeyPrefix,
              ),
              _ValueRow(
                label: Strings.connectionLabel,
                value: switch (model.connection) {
                  RadioConnection.connected => Strings.connected,
                  RadioConnection.disconnected => Strings.disconnected,
                  RadioConnection.connecting => Strings.connecting,
                },
              ),
              const _SectionHeader(Strings.sectionRadio),
              _ValueRow(
                label: Strings.frequencyLabel,
                value: device.frequencyLabel,
              ),
              _ValueRow(
                label: Strings.bandwidthLabel,
                value: device.bandwidthLabel,
              ),
              _ValueRow(
                label: Strings.spreadingFactorLabel,
                value: 'SF${device.sf}',
              ),
              _ValueRow(
                label: Strings.codingRateLabel,
                value: '${device.cr}/5',
              ),
              _ValueRow(
                label: Strings.txPowerLabel,
                value: '${device.txPowerDbm} dBm',
              ),
              _ValueRow(
                label: Strings.pathHashModeLabel,
                value: '${device.pathHashMode + 1} byte',
              ),
              const _SectionHeader(Strings.sectionBatteryStorage),
              _ValueRow(
                label: Strings.batteryLabel,
                value: device.batteryLabel,
              ),
              _ValueRow(
                label: Strings.storageLabel,
                value: device.storageLabel,
              ),
              const _SectionHeader(Strings.sectionNetwork),
              _ValueRow(
                label: Strings.channelSlotsLabel,
                value: '${device.channelSlots}',
              ),
              _ValueRow(
                label: Strings.contactCapLabel,
                value: '${device.contactCap}',
              ),
            ],
            if (controller != null) ...<Widget>[
              const _SectionHeader(Strings.sectionTools),
              ListTile(
                leading: const Icon(Icons.tune),
                title: const Text(Strings.radioSettingsTitle),
                onTap: connected
                    ? () => _push(
                        context,
                        RadioSettingsPage(controller: controller!),
                      )
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.terminal),
                title: const Text(Strings.cliConsoleTitle),
                onTap: connected
                    ? () => _push(
                        context,
                        CliConsolePage(controller: controller!),
                      )
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.insights),
                title: const Text(Strings.statsTitle),
                onTap: connected
                    ? () => _push(context, StatsPage(controller: controller!))
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.settings_input_component),
                title: const Text(Strings.customVarsTitle),
                onTap: connected
                    ? () => _push(
                        context,
                        CustomVarsPage(controller: controller!),
                      )
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: const Text(Strings.channelsTitle),
                onTap: connected
                    ? () =>
                          _push(context, ChannelsPage(controller: controller!))
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.build_outlined),
                title: const Text(Strings.advancedToolsTitle),
                onTap: connected
                    ? () => _push(
                        context,
                        AdvancedToolsPage(controller: controller!),
                      )
                    : null,
              ),
              const _SectionHeader(Strings.sectionMaintenance),
              ListTile(
                leading: const Icon(Icons.password),
                title: const Text(Strings.pinRow),
                onTap: connected ? () => _editPin(context, controller!) : null,
              ),
              ListTile(
                leading: const Icon(Icons.key),
                title: const Text(Strings.exportPrivateKeyRow),
                onTap: connected
                    ? () => _exportKey(context, controller!)
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.vpn_key_outlined),
                title: const Text(Strings.importPrivateKeyRow),
                onTap: connected
                    ? () => _importKey(context, controller!)
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text(Strings.rebootRow),
                onTap: connected
                    ? () => _confirmReboot(context, controller!)
                    : null,
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever),
                iconColor: MeshbaseColors.danger,
                textColor: MeshbaseColors.danger,
                title: const Text(Strings.factoryResetRow),
                onTap: connected
                    ? () => _confirmFactoryReset(context, controller!)
                    : null,
              ),
            ],
          ],
        );
      },
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (BuildContext context) => page));
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editPin(
    BuildContext context,
    RadioController controller,
  ) async {
    final text = await promptText(
      context,
      title: Strings.pinRow,
      hint: Strings.pinHint,
      keyboardType: TextInputType.number,
    );
    if (text == null) return;
    if (!context.mounted) return;
    final pin = int.tryParse(text);
    if (pin == null || (pin != 0 && (pin < 100000 || pin > 999999))) {
      _snack(context, Strings.invalidValue);
      return;
    }
    try {
      await controller.setPin(pin);
      if (context.mounted) _snack(context, Strings.pinTakesEffectAtBoot);
    } on Object catch (error) {
      if (context.mounted) _snack(context, '$error');
    }
  }

  Future<void> _exportKey(
    BuildContext context,
    RadioController controller,
  ) async {
    try {
      final key = await controller.exportPrivateKey();
      if (!context.mounted) return;
      if (key == null) {
        _snack(context, Strings.disabledFeature);
        return;
      }
      final hex = hexOfBytes(key);
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text(Strings.exportedKeyTitle),
          content: SelectableText(
            hex,
            style: const TextStyle(fontFamily: 'monospace'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: hex));
                Navigator.of(dialogContext).pop();
                _snack(context, Strings.copiedToClipboard);
              },
              child: const Text(Strings.copyAction),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(Strings.cancelAction),
            ),
          ],
        ),
      );
    } on Object catch (error) {
      if (context.mounted) _snack(context, '$error');
    }
  }

  Future<void> _importKey(
    BuildContext context,
    RadioController controller,
  ) async {
    final text = await promptText(
      context,
      title: Strings.importPrivateKeyRow,
      hint: Strings.privateKeyHint,
    );
    if (text == null) return;
    if (!context.mounted) return;
    final key = parseHexBytes(text, length: 64);
    if (key == null) {
      _snack(context, Strings.invalidValue);
      return;
    }
    try {
      final ok = await controller.importPrivateKey(key);
      if (context.mounted) {
        _snack(context, ok ? Strings.changeApplied : Strings.disabledFeature);
      }
    } on Object catch (error) {
      if (context.mounted) _snack(context, '$error');
    }
  }

  Future<void> _confirmReboot(
    BuildContext context,
    RadioController controller,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.rebootConfirmTitle),
        content: const Text(Strings.rebootConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.rebootRow),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await controller.reboot();
      if (context.mounted) _snack(context, Strings.commandSent);
    } on Object catch (error) {
      if (context.mounted) _snack(context, '$error');
    }
  }

  Future<void> _confirmFactoryReset(
    BuildContext context,
    RadioController controller,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.factoryResetConfirmTitle),
        content: const Text(Strings.factoryResetConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.factoryResetRow),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await controller.factoryReset();
      if (context.mounted) _snack(context, Strings.commandSent);
    } on Object catch (error) {
      if (context.mounted) _snack(context, '$error');
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: MeshbaseColors.textSecondary, letterSpacing: 0.8),
      ),
    );
  }
}

class _SectionNote extends StatelessWidget {
  const _SectionNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MeshbaseColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: MeshbaseColors.textSecondary),
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      title: Text(label),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Text(
          value,
          textAlign: TextAlign.end,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: MeshbaseColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
