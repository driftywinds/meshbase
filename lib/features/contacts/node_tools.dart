import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/result_sheet.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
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

/// Prompts for a node's admin password and waits for the radio's own
/// `LOGIN_SUCCESS` / `LOGIN_FAIL` push before treating the login as complete.
///
/// The SENT reply to `CMD_SEND_LOGIN` only means the request went on the air;
/// the remote node's answer arrives later as a push (`MyMesh.cpp:681-708`).
/// When the user asks to remember the password it is stored only after that
/// success, so a rejected password can never replace a working one.
Future<bool> loginToNode(
  BuildContext context,
  RadioController controller,
  ContactView contact,
) async {
  String? saved;
  try {
    saved = await controller.rememberedPassword(contact.publicKeyHex);
  } on Object {
    // Secure storage being unavailable must not block logging in.
  }
  final hadSaved = saved != null;
  if (!context.mounted) return false;
  final input = await showDialog<_LoginInput>(
    context: context,
    builder: (BuildContext dialogContext) => _LoginDialog(
      nodeName: contact.name,
      initialPassword: saved ?? '',
      initialRemember: saved != null,
    ),
  );
  if (input == null || !context.mounted) return false;
  final prefix = contact.publicKeyPrefix;
  try {
    final event = await sendAndWait<RadioEvent>(
      controller,
      () => controller.login(
        pubkey: bytesFromHex(contact.publicKeyHex),
        password: input.password,
      ),
      (RadioEvent event) =>
          (event is LoginSucceeded &&
              hexOf(event.info.pubkeyPrefix) == prefix) ||
          (event is LoginFailed && hexOf(event.info.pubkeyPrefix) == prefix),
    );
    final succeeded = event is LoginSucceeded;
    if (succeeded) {
      try {
        if (input.remember && input.password.isNotEmpty) {
          await controller.rememberPassword(
            contact.publicKeyHex,
            input.password,
          );
        } else if (!input.remember && hadSaved) {
          await controller.forgetPassword(contact.publicKeyHex);
        }
      } on Object {
        if (context.mounted) _snack(context, Strings.passwordRememberFailed);
      }
    }
    if (context.mounted) {
      _snack(context, succeeded ? Strings.loginSuccess : Strings.loginFailed);
    }
    return succeeded;
  } on TimeoutException {
    if (context.mounted) _snack(context, Strings.noResponse);
  } on Object catch (error) {
    if (context.mounted) _snack(context, describeError(error));
  }
  return false;
}

final class _LoginInput {
  const _LoginInput({required this.password, required this.remember});

  final String password;
  final bool remember;
}

class _LoginDialog extends StatefulWidget {
  const _LoginDialog({
    required this.nodeName,
    required this.initialPassword,
    required this.initialRemember,
  });

  final String nodeName;
  final String initialPassword;
  final bool initialRemember;

  @override
  State<_LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<_LoginDialog> {
  late final TextEditingController _password = TextEditingController(
    text: widget.initialPassword,
  );
  late bool _remember = widget.initialRemember;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context)
        .pop(_LoginInput(password: _password.text, remember: _remember));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text(Strings.loginAction),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.nodeName, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: MeshbaseSpace.lg),
          TextField(
            controller: _password,
            autofocus: true,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            maxLength: 15,
            decoration: const InputDecoration(
              hintText: Strings.passwordHint,
              counterText: '',
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: MeshbaseSpace.md),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(Strings.rememberPasswordLabel),
            subtitle: const Text(Strings.rememberPasswordHint),
            value: _remember,
            onChanged: (bool value) => setState(() => _remember = value),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(Strings.cancelAction),
        ),
        TextButton(onPressed: _save, child: const Text(Strings.saveAction)),
      ],
    );
  }
}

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
    var fields = const <ResultField>[];
    try {
      final lines = telemetryLines(parseCayenneLpp(event.response.data));
      body = lines.isEmpty ? Strings.telemetryEmpty : lines.join('\n');
      fields = <ResultField>[
        for (final line in lines)
          if (line.contains(':'))
            ResultField(
              label: line.split(':').first.trim(),
              value: line.split(':').skip(1).join(':').trim(),
            ),
      ];
    } on FormatException {
      body = hexOrDash(hexOf(event.response.data));
    }
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    await showResultSheet(
      context,
      title:
          '${contact.name} · ${Strings.telemetryTitle} · '
          '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
      transcript: body,
      fields: fields,
    );
  } on TimeoutException {
    if (context.mounted) _snack(context, Strings.noResponse);
  } on Object catch (error) {
    if (context.mounted) _snack(context, describeError(error));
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
      scrollable: true,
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
    if (context.mounted) _snack(context, describeError(error));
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
    if (context.mounted) _snack(context, describeError(error));
    return;
  }
  if (!context.mounted) return;
  final action = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text(Strings.floodScopeAction),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${Strings.defaultScopeLabel}: ${defaultScope.name ?? '—'}',
            style: TextStyle(color: context.palette.textSecondary),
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
    if (context.mounted) _snack(context, describeError(error));
  }
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
