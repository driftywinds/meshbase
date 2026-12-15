import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../settings/input_dialog.dart';
import 'telemetry_format.dart';

Duration eventTimeout(int estimatedTimeoutMs) =>
    Duration(milliseconds: estimatedTimeoutMs > 0 ? estimatedTimeoutMs : 5000);

/// Subscribes to [RadioController.events] before sending so a push that lands
/// before the response is still caught, then waits for the matching event
/// within the timeout the radio suggested.
Future<T> sendAndWait<T extends RadioEvent>(
  RadioController radio,
  Future<SentInfo> Function() send,
  bool Function(T event) test,
) async {
  final completer = Completer<T>();
  late StreamSubscription<RadioEvent> subscription;
  subscription = radio.events.listen((RadioEvent event) {
    if (event is T && test(event) && !completer.isCompleted) {
      completer.complete(event);
    }
  });
  try {
    final sent = await send();
    return await completer.future.timeout(
      eventTimeout(sent.estimatedTimeoutMs),
    );
  } finally {
    // The subscription is dead once we return; not awaiting the cancel keeps
    // a root-zone completed future out of fake-async widget tests.
    unawaited(subscription.cancel());
  }
}

Future<T> waitForEvent<T extends RadioEvent>(
  RadioController radio,
  bool Function(T event) test,
  int estimatedTimeoutMs,
) => radio.events
    .where((RadioEvent event) => event is T)
    .cast<T>()
    .firstWhere(test)
    .timeout(eventTimeout(estimatedTimeoutMs));

/// Requests telemetry from [contact] and shows the decoded CayenneLPP lines.
Future<void> requestTelemetryAndShow(
  BuildContext context,
  RadioController controller,
  ContactView contact,
) async {
  final prefix = contact.publicKeyPrefix;
  try {
    final event = await sendAndWait<TelemetryReceived>(
      controller,
      () => controller.requestTelemetry(bytesFromHex(contact.publicKeyHex)),
      (TelemetryReceived e) => hexOf(e.response.pubkeyPrefix) == prefix,
    );
    if (!context.mounted) return;
    String body;
    try {
      final lines = telemetryLines(parseCayenneLpp(event.response.data));
      body = lines.isEmpty ? Strings.telemetryEmpty : lines.join('\n');
    } on FormatException {
      body = hexOrDash(hexOf(event.response.data));
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text(Strings.telemetryTitle),
        content: SelectableText(
          body,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(Strings.cancelAction),
          ),
        ],
      ),
    );
  } on TimeoutException {
    if (context.mounted) _snack(context, Strings.noResponse);
  } on Object catch (error) {
    if (context.mounted) _snack(context, '$error');
  }
}

/// Changes the global path hash mode (`CMD_SET_PATH_HASH_MODE`): 0 = 1 byte,
/// 1 = 2 bytes, 2 = 3 bytes (`MyMesh.cpp:1495-1502`).
Future<void> showPathHashModeDialog(
  BuildContext context,
  RadioController controller,
) async {
  final current = controller.model.device?.pathHashMode ?? 0;
  final chosen = await showDialog<int>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text(Strings.pathHashModeLabel),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var mode = 0; mode < 3; mode++)
            ListTile(
              leading: Icon(
                mode == current ? Icons.radio_button_checked : Icons.circle,
                size: 18,
              ),
              title: Text('${mode + 1} byte'),
              onTap: () => Navigator.of(dialogContext).pop(mode),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text(Strings.cancelAction),
        ),
      ],
    ),
  );
  if (chosen == null) return;
  if (chosen == current) return;
  try {
    await controller.setPathHashMode(chosen);
    if (context.mounted) _snack(context, Strings.pathHashModeSaved);
  } on Object catch (error) {
    if (context.mounted) _snack(context, '$error');
  }
}

/// Session and default flood scope controls: the session override is
/// `CMD_SET_FLOOD_SCOPE_KEY` (key, or unscoped) and the persisted default is
/// `CMD_SET_DEFAULT_FLOOD_SCOPE` (`MyMesh.cpp:1969-2005`).
Future<void> showFloodScopeDialog(
  BuildContext context,
  RadioController controller,
) async {
  FloodScope defaultScope;
  try {
    defaultScope = await controller.getDefaultFloodScope();
  } on Object catch (error) {
    if (context.mounted) _snack(context, '$error');
    return;
  }
  if (!context.mounted) return;
  final action = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: const Text(Strings.floodScopeAction),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${Strings.defaultScopeLabel}: ${defaultScope.name ?? '—'}',
            style: const TextStyle(color: MeshbaseColors.textSecondary),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(Strings.useDefaultScopeAction),
            onTap: () => Navigator.of(dialogContext).pop('default'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(Strings.unscopedAction),
            onTap: () => Navigator.of(dialogContext).pop('unscoped'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(Strings.setSessionKeyAction),
            onTap: () => Navigator.of(dialogContext).pop('key'),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text(Strings.cancelAction),
        ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  try {
    if (action == 'default') {
      await controller.setFloodScopeKey(key: null, unscoped: false);
    } else if (action == 'unscoped') {
      await controller.setFloodScopeKey(unscoped: true);
    } else if (action == 'key') {
      final text = await promptText(
        context,
        title: Strings.setSessionKeyAction,
        hint: Strings.sessionKeyHint,
      );
      if (text == null) return;
      final key = parseHexBytes(text, length: 16);
      if (key == null) {
        if (context.mounted) _snack(context, Strings.invalidValue);
        return;
      }
      await controller.setFloodScopeKey(key: key);
    }
    if (context.mounted) _snack(context, Strings.scopeApplied);
  } on Object catch (error) {
    if (context.mounted) _snack(context, '$error');
  }
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
