import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';

/// Two top tabs: `App` and `MeshCore`.
class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  static const String appVersion = '0.5.1';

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
          ],
        );
      },
    );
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
