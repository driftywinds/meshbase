import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';

/// Only fixed public paths can leave the app. Never include radio or chat data.
enum ManualTopic {
  home('/'),
  search('/chats/search/'),
  inbox('/chats/inbox/'),
  compose('/chats/compose/'),
  channels('/chats/channels/'),
  outbox('/chats/outbox/'),
  filters('/chats/filters/'),
  add('/contacts/add/'),
  directory('/contacts/directory/'),
  heard('/contacts/heard/'),
  tools('/contacts/tools/'),
  map('/maps/map-basics/'),
  offline('/maps/offline-maps/'),
  coverage('/maps/coverage/'),
  terrain('/maps/terrain/'),
  trails('/maps/trails-and-drawings/'),
  fieldMode('/maps/field-mode/'),
  firstRadio('/start/first-radio/'),
  bluetooth('/radio/bluetooth/'),
  tuning('/radio/tuning/'),
  profiles('/radio/profiles/'),
  health('/insights/health/'),
  troubleshooting('/insights/troubleshooting/'),
  compareExport('/telemetry/compare-export/'),
  console('/tools/console/'),
  appearance('/settings/appearance/'),
  backups('/settings/backups/');

  const ManualTopic(this.path);
  final String path;
}

const _channel = MethodChannel('com.dw.meshbase/manual');

Future<void> openManual(BuildContext context, ManualTopic topic) => _openPage(
  context,
  method: 'open',
  argument: topic.path,
  link: Uri.https('meshbase.drifty.win', topic.path),
);

/// Opens the OpenStreetMap copyright page behind the map credit. The address is
/// fixed on the Android side too, so no map position leaves the app with it.
Future<void> openMapCopyright(BuildContext context) => _openPage(
  context,
  method: 'openMapCopyright',
  link: Uri.parse(context.messages.mapCopyrightUrl),
);

Future<void> _openPage(
  BuildContext context, {
  required String method,
  required Uri link,
  String? argument,
}) async {
  try {
    if (await _channel.invokeMethod<bool>(method, argument) == true) return;
  } on PlatformException {
    // Offer the same link for devices without an available browser.
  } on MissingPluginException {
    // A host without Android integration can still copy the link.
  }
  if (!context.mounted) return;
  final labels = context.messages;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(labels.manualUnavailable),
      action: SnackBarAction(
        label: labels.manualCopyLink,
        onPressed: () =>
            Clipboard.setData(ClipboardData(text: link.toString())),
      ),
    ),
  );
}

class ManualHelpButton extends StatelessWidget {
  const ManualHelpButton(this.topic, {super.key});
  final ManualTopic topic;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.messages.userManual,
    icon: const Icon(Icons.help_outline),
    onPressed: () => openManual(context, topic),
  );
}
