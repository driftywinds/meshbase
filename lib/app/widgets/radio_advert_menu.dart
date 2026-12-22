import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/contact_qr.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../theme/meshbase_theme.dart';
import 'manual_help.dart';
import 'meshbase_popup_menu_button.dart';

enum RadioAdvertAction { zeroHop, flood, clipboard, manual }

/// Top-bar advert actions shared by the four main tabs through the main-tab
/// toolbar. The menu is always present and is never part of the
/// configurable icon pool.
class RadioAdvertMenu extends StatelessWidget {
  const RadioAdvertMenu({
    required this.model,
    required this.manualTopic,
    this.controller,
    super.key,
  });

  final AppModel model;
  final ManualTopic manualTopic;
  final RadioController? controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return MeshbasePopupMenuButton<RadioAdvertAction>(
      tooltip: strings.advertActionsTooltip,
      icon: const Icon(Icons.more_vert),
      onSelected: (RadioAdvertAction action) => _run(context, action),
      itemBuilder: (BuildContext context) =>
          <PopupMenuEntry<RadioAdvertAction>>[
            PopupMenuItem<RadioAdvertAction>(
              value: RadioAdvertAction.zeroHop,
              height: 64,
              child: _MenuRow(
                icon: Icons.podcasts,
                label: strings.advertZeroHopOption,
                subtitle: strings.advertZeroHopSubtitle,
              ),
            ),
            PopupMenuItem<RadioAdvertAction>(
              value: RadioAdvertAction.flood,
              height: 64,
              child: _MenuRow(
                icon: Icons.cell_tower,
                label: strings.advertFloodRoutedOption,
                subtitle: strings.advertFloodRoutedSubtitle,
              ),
            ),
            PopupMenuItem<RadioAdvertAction>(
              value: RadioAdvertAction.clipboard,
              child: _MenuRow(
                icon: Icons.content_copy,
                label: strings.advertToClipboardOption,
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem<RadioAdvertAction>(
              value: RadioAdvertAction.manual,
              child: _MenuRow(
                icon: Icons.help_outline,
                label: strings.userManual,
              ),
            ),
          ],
    );
  }

  Future<void> _run(BuildContext context, RadioAdvertAction action) async {
    if (action == RadioAdvertAction.manual) {
      await openManual(context, manualTopic);
      return;
    }
    if (action == RadioAdvertAction.clipboard) {
      await _copyContact(context);
      return;
    }
    final radio = controller;
    if (radio == null || model.connection != RadioConnection.connected) {
      _snack(context, strings.noRadioForTools);
      return;
    }
    final flood = action == RadioAdvertAction.flood;
    try {
      await radio.sendSelfAdvert(flood: flood);
      if (!context.mounted) return;
      _showSuccess(
        context,
        flood
            ? strings.advertQueuedFlood(strings.advertFloodScope)
            : strings.advertQueuedZeroHop,
        flood ? strings.advertQueuedFloodBody : strings.advertQueuedZeroHopBody,
      );
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  Future<void> _copyContact(BuildContext context) async {
    final device = model.device;
    if (device == null) {
      _snack(context, strings.noRadioForTools);
      return;
    }
    final nodeName = device.nodeName.trim();
    final name = nodeName.isEmpty ? device.name.trim() : nodeName;
    try {
      final uri = buildContactQrUri(
        name: name,
        publicKeyHex: device.publicKeyHex,
        type: 1,
      );
      await Clipboard.setData(ClipboardData(text: uri));
      if (!context.mounted) return;
      _showSuccess(
        context,
        strings.clipboardSuccessTitle,
        strings.clipboardSuccessBody,
      );
    } on Object catch (error) {
      if (context.mounted) {
        _snack(
          context,
          error is ArgumentError ? strings.myQrUnusable : describeError(error),
        );
      }
    }
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showSuccess(BuildContext context, String title, String body) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: context.palette.accent,
        duration: const Duration(seconds: 4),
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.check,
                color: context.palette.onAccent,
                size: 20,
              ),
            ),
            const SizedBox(width: MeshbaseSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: context.palette.onAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: context.palette.onAccent),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.subtitle});

  final IconData icon;
  final String label;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: context.palette.textSecondary),
        const SizedBox(width: MeshbaseSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              if (subtitle case final subtitle?)
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.palette.textSecondary),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
