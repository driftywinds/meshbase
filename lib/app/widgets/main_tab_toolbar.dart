import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../../core/toolbar_config.dart';
import '../../features/connect/connect_page.dart';
import '../../features/scan/lora_scan_page.dart';
import '../../features/tools/signal_info.dart';
import '../theme/meshbase_theme.dart';
import 'manual_help.dart';
import 'radio_advert_menu.dart';

/// One disconnect confirmation for the toolbar and Settings: disconnecting
/// interrupts sends and leaves new messages waiting until the radio is back.
Future<bool?> confirmRadioDisconnect(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (BuildContext dialogContext) => AlertDialog(
    scrollable: true,
    actionsOverflowButtonSpacing: MeshbaseSpace.md,
    title: Text(strings.disconnectConfirmTitle),
    content: Text(strings.disconnectConfirmBody),
    actions: <Widget>[
      TextButton(
        key: const ValueKey<String>('radio-disconnect-cancel'),
        onPressed: () => Navigator.of(dialogContext).pop(false),
        child: Text(strings.cancelAction),
      ),
      TextButton(
        key: const ValueKey<String>('radio-disconnect-confirm'),
        onPressed: () => Navigator.of(dialogContext).pop(true),
        child: Text(strings.disconnectAction),
      ),
    ],
  ),
);

/// Top-right actions shared by the four main tabs only: Chats, Contacts, Map
/// and Settings.
///
/// The advert (three-dot) menu is always present and is never part of the
/// optional selection or order. Optional icons follow [AppModel.toolbarConfig]
/// left to right and rebuild whenever the preference changes.
class MainTabToolbar extends StatelessWidget {
  const MainTabToolbar({
    required this.model,
    this.controller,
    this.leading = const [],
    this.manualTopic = ManualTopic.home,
    super.key,
  });
  final List<Widget> leading;
  final ManualTopic manualTopic;

  final AppModel model;
  final RadioController? controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final actions = model.toolbarConfig.actions;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final button in [
              ...leading,
              for (final action in actions) _action(context, action),
              RadioAdvertMenu(
                manualTopic: manualTopic,
                model: model,
                controller: controller,
              ),
            ])
              SizedBox(
                width: MediaQuery.sizeOf(context).width < 360 ? 40 : 44,
                height: 48,
                child: button,
              ),
          ],
        );
      },
    );
  }

  Widget _action(BuildContext context, ToolbarAction action) =>
      switch (action) {
        ToolbarAction.bluetooth => _BluetoothAction(
          key: const ValueKey<String>('toolbar-bluetooth'),
          child: _BluetoothActionBody(model: model, controller: controller),
        ),
        ToolbarAction.signalInfo => SignalInfoAction(
          key: const ValueKey<String>('toolbar-signal-info'),
          model: model,
          controller: controller,
        ),
        ToolbarAction.loraScan => IconButton(
          key: const ValueKey<String>('toolbar-lora-scan'),
          tooltip: strings.loraScanTitle,
          icon: const Icon(Icons.radar),
          onPressed: () =>
              openLoraScan(context, model: model, controller: controller),
        ),
      };
}

/// The radio state button in the main-tab toolbar. White and disabled-looking
/// when there is no radio; green when a real radio is connected. Tapping it
/// asks to disconnect when connected, or opens the scan screen otherwise.
class _BluetoothAction extends StatelessWidget {
  const _BluetoothAction({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Show the active link rather than implying an experimental session uses BLE.
IconData connectedRadioIcon(RadioController? controller) =>
    controller?.usbLink == true
    ? Icons.usb
    : controller?.manualLink == true
    ? Icons.wifi
    : Icons.bluetooth_connected;

class _BluetoothActionBody extends StatelessWidget {
  const _BluetoothActionBody({required this.model, required this.controller});

  final AppModel model;
  final RadioController? controller;

  bool get _radioConnected => model.connection == RadioConnection.connected;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final connected = _radioConnected;
    final canTap = connected || controller != null;
    final connecting = model.connection == RadioConnection.connecting;
    final state = connected
        ? strings.radioConnectedState
        : connecting
        ? strings.radioConnectingTooltip
        : strings.radioNotConnectedState;
    // Keep one live semantics node for the icon and its current state. The
    // IconButton's tooltip message supplies the explanatory text to TalkBack.
    return Semantics(
      container: true,
      button: true,
      label: state,
      hint: '${strings.radioConnectionTooltip} — $state',
      child: ExcludeSemantics(
        excluding: true,
        child: IconButton(
          tooltip: strings.radioConnectionTooltip,
          onPressed: canTap ? () => _onPressed(context) : null,
          icon: Icon(
            connected
                ? connectedRadioIcon(controller)
                : Icons.bluetooth_disabled,
            size: 20,
            color: connected
                ? context.palette.accent
                : context.palette.textPrimary,
          ),
        ),
      ),
    );
  }

  Future<void> _onPressed(BuildContext context) async {
    if (_radioConnected) {
      final confirmed = await confirmRadioDisconnect(context);
      if (confirmed == true) {
        await controller?.disconnect();
      }
      return;
    }
    final scannerController = controller;
    if (scannerController == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            ConnectPage(controller: scannerController),
      ),
    );
  }
}
