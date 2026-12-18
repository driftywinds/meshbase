import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../../core/toolbar_config.dart';
import '../../features/connect/connect_page.dart';
import '../../features/scan/lora_scan_page.dart';
import '../../features/tools/signal_info.dart';
import '../theme/meshbase_theme.dart';
import 'radio_advert_menu.dart';

/// Top-right actions shared by the four main tabs only: Chats, Contacts, Map
/// and Settings.
///
/// The advert (three-dot) menu is always present and is never part of the
/// optional selection or order. Optional icons follow [AppModel.toolbarConfig]
/// left to right and rebuild whenever the preference changes.
class MainTabToolbar extends StatelessWidget {
  const MainTabToolbar({required this.model, this.controller, super.key});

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
            for (final action in actions) _action(context, action),
            RadioAdvertMenu(model: model, controller: controller),
          ],
        );
      },
    );
  }

  Widget _action(BuildContext context, ToolbarAction action) =>
      switch (action) {
        ToolbarAction.bluetooth => _BluetoothAction(
          key: const ValueKey<String>('toolbar-bluetooth'),
          model: model,
          controller: controller,
        ),
        ToolbarAction.signalInfo => SignalInfoAction(
          key: const ValueKey<String>('toolbar-signal-info'),
          model: model,
          controller: controller,
        ),
        ToolbarAction.loraScan => IconButton(
          key: const ValueKey<String>('toolbar-lora-scan'),
          tooltip: Strings.loraScanTitle,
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
  const _BluetoothAction({
    required this.model,
    required this.controller,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  bool get _radioConnected => model.connection == RadioConnection.connected;

  @override
  Widget build(BuildContext context) {
    final connected = _radioConnected;
    final canTap = connected || controller != null;
    return IconButton(
      tooltip: connected
          ? Strings.connectedTooltip
          : Strings.notConnectedTooltip,
      onPressed: canTap ? () => _onPressed(context) : null,
      icon: Icon(
        connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
        size: 20,
        color: connected ? context.palette.accent : context.palette.textPrimary,
      ),
    );
  }

  Future<void> _onPressed(BuildContext context) async {
    if (_radioConnected) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text(Strings.disconnectConfirmTitle),
          content: const Text(Strings.disconnectConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(Strings.cancelAction),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(Strings.disconnectAction),
            ),
          ],
        ),
      );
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
