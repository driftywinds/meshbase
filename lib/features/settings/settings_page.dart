import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../connect/connect_page.dart';
import '../tools/activity_page.dart';
import '../tools/advanced_tools_page.dart';
import '../tools/cli_console_page.dart';
import '../tools/custom_vars_page.dart';
import '../tools/stats_page.dart';
import 'channels_page.dart';
import 'input_dialog.dart';
import 'radio_settings_page.dart';

/// Two top tabs: `MeshCore` and `App`.
///
/// MeshCore is the default because the tab exists to drive the radio. The last
/// tab the user opened is stored in the app database, so reopening Settings
/// returns to it; with no stored value the app starts on MeshCore.
class SettingsPage extends StatefulWidget {
  const SettingsPage({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  static const String appVersion = '1.2.1';

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(_persistTab);

  @override
  void initState() {
    super.initState();
    unawaited(_restoreTab());
  }

  Future<void> _restoreTab() async {
    final saved = await widget.controller?.store?.loadSettingsTab();
    if (!mounted || saved == null) return;
    _tabs.index = saved;
  }

  void _persistTab() {
    if (_tabs.indexIsChanging) return;
    final store = widget.controller?.store;
    if (store == null) return;
    unawaited(store.saveSettingsTab(_tabs.index));
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_persistTab)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.tabSettings),
        bottom: TabBar(
          controller: _tabs,
          tabs: const <Widget>[
            Tab(text: Strings.meshCoreTab),
            Tab(text: Strings.appTab),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: <Widget>[
          _MeshCoreTab(model: widget.model, controller: widget.controller),
          const _AppTab(),
        ],
      ),
    );
  }
}

class _AppTab extends StatelessWidget {
  const _AppTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.gutter,
            MeshbaseSpace.lg,
            MeshbaseSpace.gutter,
            MeshbaseSpace.sm,
          ),
          child: Row(
            children: <Widget>[
              const MeshLogo(size: 48, excludeFromSemantics: true),
              const SizedBox(width: MeshbaseSpace.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    Strings.appName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    Strings.appTagline,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: MeshbaseColors.textSecondary),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SectionHeader(Strings.sectionAppearance),
        const MeshCard(
          children: <Widget>[
            ListTile(
              leading: Icon(Icons.dark_mode_outlined),
              title: Text(Strings.themeLabel),
              trailing: Text(
                Strings.themeDark,
                style: TextStyle(color: MeshbaseColors.textSecondary),
              ),
            ),
          ],
        ),
        const SectionHeader(Strings.sectionAbout),
        MeshCard(
          children: <Widget>[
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
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: Strings.appName,
                applicationVersion: SettingsPage.appVersion,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.gutter + 4,
            MeshbaseSpace.lg,
            MeshbaseSpace.gutter + 4,
            0,
          ),
          child: Text(
            Strings.aboutBody,
            style: Theme.of(context).textTheme.bodySmall,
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
        final nodeName = device == null || device.nodeName.trim().isEmpty
            ? null
            : device.nodeName;
        return ListView(
          padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
          children: <Widget>[
            if (device == null)
              const StatusBanner(text: Strings.settingsEmptyBody)
            else if (!connected)
              const StatusBanner(
                text: Strings.radioDisconnectedBar,
                icon: Icons.link_off,
              ),
            if (controller != null && connected && device != null)
              _ConnectedCard(
                device: device,
                nodeName: nodeName,
                onDisconnect: () => unawaited(controller!.disconnect()),
              )
            else if (controller != null)
              MeshCard(
                margin: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.lg,
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.xs,
                ),
                children: <Widget>[
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: MeshbaseSpace.lg,
                      vertical: MeshbaseSpace.xs,
                    ),
                    leading: const MeshAvatar(
                      seed: Strings.connectRadio,
                      icon: Icons.bluetooth,
                    ),
                    title: const Text(Strings.connectRadio),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (BuildContext context) =>
                            ConnectPage(controller: controller!),
                      ),
                    ),
                  ),
                ],
              ),
            if (device != null) ...<Widget>[
              const SectionHeader(Strings.sectionDevice),
              MeshCard(
                children: <Widget>[
                  ValueRow(label: Strings.deviceLabel, value: device.name),
                  ValueRow(
                    label: Strings.firmwareLabel,
                    value: device.firmware,
                  ),
                  ValueRow(
                    label: Strings.nodeNameLabel,
                    value: device.nodeName,
                  ),
                  ValueRow(
                    label: Strings.publicKeyLabel,
                    value: device.publicKeyPrefix,
                    monospace: true,
                  ),
                  ValueRow(
                    label: Strings.connectionLabel,
                    value: switch (model.connection) {
                      RadioConnection.connected => Strings.connected,
                      RadioConnection.disconnected => Strings.disconnected,
                      RadioConnection.connecting => Strings.connecting,
                    },
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionRadio),
              MeshCard(
                children: <Widget>[
                  ValueRow(
                    label: Strings.frequencyLabel,
                    value: device.frequencyLabel,
                  ),
                  ValueRow(
                    label: Strings.bandwidthLabel,
                    value: device.bandwidthLabel,
                  ),
                  ValueRow(
                    label: Strings.spreadingFactorLabel,
                    value: 'SF${device.sf}',
                  ),
                  ValueRow(
                    label: Strings.codingRateLabel,
                    value: '${device.cr}/5',
                  ),
                  ValueRow(
                    label: Strings.txPowerLabel,
                    value: '${device.txPowerDbm} dBm',
                  ),
                  ValueRow(
                    label: Strings.pathHashModeLabel,
                    value: '${device.pathHashMode + 1} byte',
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionBatteryStorage),
              MeshCard(
                children: <Widget>[
                  ValueRow(
                    label: Strings.batteryLabel,
                    value: device.batteryLabel,
                  ),
                  ValueRow(
                    label: Strings.storageLabel,
                    value: device.storageLabel,
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionNetwork),
              MeshCard(
                children: <Widget>[
                  ValueRow(
                    label: Strings.channelSlotsLabel,
                    value: '${device.channelSlots}',
                  ),
                  ValueRow(
                    label: Strings.contactCapLabel,
                    value: '${device.contactCap}',
                  ),
                ],
              ),
            ],
            if (controller != null) ...<Widget>[
              const SectionHeader(Strings.sectionTools),
              MeshCard(
                children: <Widget>[
                  _ActionTile(
                    icon: Icons.tune,
                    title: Strings.radioSettingsTitle,
                    enabled: connected,
                    onTap: () => _push(
                      context,
                      RadioSettingsPage(controller: controller!),
                    ),
                  ),
                  _ActionTile(
                    icon: Icons.terminal,
                    title: Strings.cliConsoleTitle,
                    enabled: connected,
                    onTap: () =>
                        _push(context, CliConsolePage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.insights,
                    title: Strings.statsTitle,
                    enabled: connected,
                    onTap: () =>
                        _push(context, StatsPage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.settings_input_component,
                    title: Strings.customVarsTitle,
                    enabled: connected,
                    onTap: () =>
                        _push(context, CustomVarsPage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.forum_outlined,
                    title: Strings.channelsTitle,
                    enabled: connected,
                    onTap: () =>
                        _push(context, ChannelsPage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.build_outlined,
                    title: Strings.advancedToolsTitle,
                    enabled: connected,
                    onTap: () => _push(
                      context,
                      AdvancedToolsPage(controller: controller!),
                    ),
                  ),
                  _ActionTile(
                    icon: Icons.receipt_long_outlined,
                    title: Strings.activityTitle,
                    enabled: true,
                    onTap: () =>
                        _push(context, ActivityPage(controller: controller!)),
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionMaintenance),
              MeshCard(
                children: <Widget>[
                  _ActionTile(
                    icon: Icons.password,
                    title: Strings.pinRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _editPin(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.key,
                    title: Strings.exportPrivateKeyRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _exportKey(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.vpn_key_outlined,
                    title: Strings.importPrivateKeyRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _importKey(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.restart_alt,
                    title: Strings.rebootRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _confirmReboot(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.delete_forever,
                    title: Strings.factoryResetRow,
                    enabled: connected,
                    chevron: false,
                    destructive: true,
                    onTap: () => _confirmFactoryReset(context, controller!),
                  ),
                ],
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

/// The "Connected to `<node>`" card at the top of the MeshCore tab: who the phone
/// is talking to, a few facts about it, and the way out.
class _ConnectedCard extends StatelessWidget {
  const _ConnectedCard({
    required this.device,
    required this.nodeName,
    required this.onDisconnect,
  });

  final RadioDevice device;
  final String? nodeName;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = nodeName ?? device.name;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.gutter,
        MeshbaseSpace.lg,
        MeshbaseSpace.gutter,
        MeshbaseSpace.xs,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          // A faint wash of the accent over the card surface says "live"
          // without shouting.
          color: Color.alphaBlend(
            MeshbaseColors.accent.withValues(alpha: 0.07),
            MeshbaseColors.surface,
          ),
          borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
          border: Border.all(
            color: MeshbaseColors.accent.withValues(alpha: 0.28),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.lg,
            MeshbaseSpace.lg,
            MeshbaseSpace.md,
            MeshbaseSpace.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                key: const ValueKey<String>('connected-card-row'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      MeshAvatar(
                        seed: title,
                        icon: Icons.bluetooth_connected,
                        size: 48,
                      ),
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: MeshbaseColors.surface,
                              width: 2.5,
                            ),
                          ),
                          child: const StatusDot(
                            color: MeshbaseColors.accent,
                            size: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: MeshbaseSpace.md),
                  Expanded(
                    child: Text(
                      Strings.connectedTo(title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: MeshbaseSpace.sm),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: MeshbaseColors.textPrimary,
                      backgroundColor: MeshbaseColors.surfaceRaised,
                      padding: const EdgeInsets.symmetric(
                        horizontal: MeshbaseSpace.lg,
                      ),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onDisconnect,
                    child: const Text(Strings.disconnectAction),
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.md),
              Padding(
                padding: const EdgeInsets.only(right: MeshbaseSpace.xs),
                child: Wrap(
                  spacing: MeshbaseSpace.sm,
                  runSpacing: MeshbaseSpace.sm,
                  children: <Widget>[
                    MeshChip(label: device.name, icon: Icons.memory),
                    MeshChip(label: device.firmware, icon: Icons.code),
                    MeshChip(
                      label: device.batteryLabel,
                      icon: Icons.battery_std,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tappable settings row. A row that needs a connected radio is dimmed, and
/// does nothing, while the radio is away.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.enabled,
    required this.onTap,
    this.chevron = true,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final bool enabled;
  final VoidCallback onTap;
  final bool chevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      iconColor: destructive ? MeshbaseColors.danger : null,
      textColor: destructive ? MeshbaseColors.danger : null,
      title: Text(title),
      trailing: chevron ? const Icon(Icons.chevron_right) : null,
      enabled: enabled,
      onTap: enabled ? onTap : null,
    );
  }
}
