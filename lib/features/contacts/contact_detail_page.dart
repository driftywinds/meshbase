import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/result_sheet.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../chats/cli_transcript_page.dart';
import '../chats/thread_route.dart';
import '../map/field_layers.dart';
import '../map/field_trace.dart';
import '../settings/input_dialog.dart';
import '../tools/insights_page.dart';
import 'contact_edit_page.dart';
import 'node_tools.dart';
import 'telemetry_format.dart';
import 'telemetry_history_page.dart';

class ContactDetailPage extends StatelessWidget {
  const ContactDetailPage({
    required this.model,
    required this.contactId,
    this.controller,
    super.key,
  });

  final AppModel model;
  final String contactId;
  final RadioController? controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final contact = model.contactById(contactId);
        if (contact == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.person_off_outlined,
              title: strings.contactsEmptyTitle,
            ),
          );
        }
        final theme = Theme.of(context);
        final connected = model.connection == RadioConnection.connected;
        final canMessage =
            contact.type == ContactType.chat ||
            (contact.type == ContactType.roomServer &&
                (controller?.isLoggedIn(contact.publicKeyPrefix) ?? false));
        final infraNode =
            contact.type == ContactType.repeater ||
            contact.type == ContactType.sensor ||
            contact.type == ContactType.roomServer;
        final loggedIn =
            controller?.isLoggedIn(contact.publicKeyPrefix) ?? false;
        final position = contact.latE6 != null && contact.lonE6 != null
            ? '${(contact.latE6! / 1e6).toStringAsFixed(5)}, '
                  '${(contact.lonE6! / 1e6).toStringAsFixed(5)}'
            : null;
        final flagLabels = <String>[
          if (contact.favourite) strings.favouriteLabel,
          if (contact.telemetryBaseAllowed) strings.telemetryBaseLabel,
          if (contact.telemetryLocationAllowed) strings.telemetryLocationLabel,
          if (contact.telemetryEnvironmentAllowed)
            strings.telemetryEnvironmentLabel,
          if (contact.remoteCliAllowed) strings.remoteCliLabel,
        ];

        return Scaffold(
          appBar: actionAppBar(
            context,
            title: contact.name,
            actions: <Widget>[
              const ManualHelpButton(ManualTopic.tools),
              if (controller != null)
                IconButton(
                  tooltip: strings.editContactAction,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: connected ? () => _edit(context, contact) : null,
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.xl,
                  MeshbaseSpace.lg,
                  MeshbaseSpace.xl,
                  MeshbaseSpace.lg,
                ),
                child: Column(
                  children: <Widget>[
                    MeshAvatar(
                      seed: contact.name,
                      size: 80,
                      icon: switch (contact.type) {
                        ContactType.repeater => Icons.cell_tower,
                        ContactType.roomServer => Icons.forum_outlined,
                        ContactType.sensor => Icons.sensors,
                        ContactType.chat || ContactType.unknown => null,
                      },
                    ),
                    const SizedBox(height: MeshbaseSpace.md),
                    Text(
                      contact.name,
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: MeshbaseSpace.sm),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: MeshbaseSpace.sm,
                      runSpacing: MeshbaseSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        MeshChip(label: contact.typeLabel),
                        if (contact.favourite)
                          MeshChip(
                            label: strings.favouriteLabel,
                            icon: Icons.star,
                            color: context.palette.favourite,
                            background: context.palette.surfaceRaised,
                          ),
                      ],
                    ),
                    const SizedBox(height: MeshbaseSpace.sm),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: MeshbaseSpace.sm,
                      runSpacing: MeshbaseSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        if (contact.lastAdvert != null)
                          Text(
                            '${strings.contactDetailHeard(formatAge(contact.lastAdvert!))} ·',
                            style: theme.textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        Text(
                          contact.pathLabel,
                          style: theme.textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (canMessage)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MeshbaseSpace.gutter,
                  ),
                  child: FilledButton.icon(
                    onPressed: () => _openThread(context, contact),
                    icon: const Icon(Icons.forum_outlined),
                    label: Text(strings.messageAction),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: context.palette.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          contact.type == ContactType.roomServer
                              ? strings.roomPostNeedsLogin
                              : strings.repeaterManagedNote,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (controller?.store != null && contact.type == ContactType.chat)
                Padding(
                  padding: const EdgeInsets.only(top: MeshbaseSpace.md),
                  child: Center(
                    child: TextButton.icon(
                      icon: const Icon(Icons.insights),
                      label: Text(strings.contactDetailDeliveryInsights),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => InsightsPage(
                            radio: controller!,
                            contact: contact,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (controller != null && infraNode) ...<Widget>[
                SectionHeader(strings.adminSection),
                MeshCard(
                  children: <Widget>[
                    if (!loggedIn)
                      _tool(
                        Icons.login,
                        strings.loginAction,
                        connected ? () => _login(context, contact) : null,
                      )
                    else ...<Widget>[
                      _tool(
                        Icons.monitor_heart_outlined,
                        strings.statusAction,
                        connected
                            ? () => _requestStatus(context, contact)
                            : null,
                      ),
                      if (model.device?.supports(14) ?? true)
                        _tool(
                          Icons.terminal,
                          strings.cliTranscriptAction,
                          () => _openCli(context, contact),
                        ),
                      _tool(
                        Icons.code,
                        strings.binaryAction,
                        connected
                            ? () => _binaryRequest(context, contact)
                            : null,
                      ),
                      _tool(
                        Icons.security,
                        strings.anonAction,
                        connected
                            ? () => _anonymousRequest(context, contact)
                            : null,
                      ),
                      _tool(
                        Icons.logout,
                        strings.logoutAction,
                        connected ? () => _logout(context, contact) : null,
                      ),
                    ],
                  ],
                ),
              ],
              if (controller != null) ...<Widget>[
                SectionHeader(strings.contactToolsSection),
                MeshCard(
                  children: <Widget>[
                    _tool(
                      Icons.refresh,
                      strings.refreshContactAction,
                      connected ? () => _refresh(context, contact) : null,
                    ),
                    _tool(
                      Icons.sensors,
                      strings.telemetryAction,
                      connected
                          ? () => _requestTelemetry(context, contact)
                          : null,
                    ),
                    if (controller!.store != null && model.device != null)
                      _tool(
                        Icons.show_chart,
                        strings.telemetryHistory,
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => TelemetryHistoryPage(
                              store: controller!.store!,
                              radio: model.device!.publicKeyHex,
                              node: contact.publicKeyHex,
                              name: contact.name,
                            ),
                          ),
                        ),
                      ),
                    _tool(
                      Icons.timeline,
                      strings.tracePathAction,
                      connected && !contact.pathUnknown && contact.hopCount > 0
                          ? () => _tracePath(context, contact)
                          : connected
                          ? () => _snack(context, strings.tracePathNeedsPath)
                          : null,
                    ),
                    _tool(
                      Icons.route_outlined,
                      strings.pathDiscoveryAction,
                      connected
                          ? () =>
                                showPathDiscovery(context, controller!, contact)
                          : null,
                    ),
                    _tool(
                      Icons.alt_route,
                      strings.advertPathAction,
                      connected
                          ? () => _showAdvertPath(context, contact)
                          : null,
                    ),
                    if (!infraNode) ...<Widget>[
                      _tool(
                        Icons.code,
                        strings.binaryAction,
                        connected
                            ? () => _binaryRequest(context, contact)
                            : null,
                      ),
                      _tool(
                        Icons.security,
                        strings.anonAction,
                        connected
                            ? () => _anonymousRequest(context, contact)
                            : null,
                      ),
                    ],
                    _tool(
                      Icons.share_outlined,
                      strings.shareContactAction,
                      connected ? () => _share(context, contact) : null,
                    ),
                    _tool(
                      Icons.file_upload_outlined,
                      strings.exportContactAction,
                      connected ? () => _export(context, contact) : null,
                    ),
                  ],
                ),
              ],
              SectionHeader(strings.contactDetailsSection),
              MeshCard(
                children: <Widget>[
                  ContactFactRow(
                    label: strings.localNameLabel,
                    value: contact.localName.trim().isEmpty
                        ? '—'
                        : contact.localName,
                    trailing: controller == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            tooltip: strings.localNameEditAction,
                            constraints: const BoxConstraints(
                              minWidth: MeshbaseTarget.minSize,
                              minHeight: MeshbaseTarget.minSize,
                            ),
                            onPressed: () => _editLocalName(context, contact),
                          ),
                  ),
                  ContactFactRow(
                    label: strings.nodeNameLabel,
                    value: contact.name,
                    trailing: controller == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            tooltip: strings.nodeNameEditAction,
                            constraints: const BoxConstraints(
                              minWidth: MeshbaseTarget.minSize,
                              minHeight: MeshbaseTarget.minSize,
                            ),
                            onPressed: () => _editNodeName(context, contact),
                          ),
                  ),
                  ContactFactRow(
                    label: strings.contactType,
                    value: contact.typeLabel,
                  ),
                  ContactFactRow(
                    label: strings.lastHeardLabel,
                    value: contact.lastAdvert == null
                        ? '—'
                        : formatDateTime(contact.lastAdvert!),
                  ),
                  ContactFactRow(
                    label: strings.connectionLabel,
                    value: contact.pathLabel,
                  ),
                  if (position != null)
                    ContactFactRow(
                      label: strings.positionLabel,
                      value: position,
                      caption: strings.positionCaption,
                      copyValue: position,
                    ),
                  ContactFactRow(
                    label: strings.flagsLabel,
                    value: flagLabels.isEmpty ? '—' : flagLabels.join(', '),
                    caption: strings.flagsCaption,
                    copyValue: flagLabels.isEmpty
                        ? null
                        : flagLabels.join(', '),
                  ),
                  if (!contact.pathUnknown)
                    ContactFactRow(
                      label: strings.pathBytesLabel,
                      value: contact.outPathHex.isEmpty
                          ? '—'
                          : contact.outPathHex,
                      monospace: true,
                      caption: strings.pathBytesCaption,
                      copyValue: contact.outPathHex.isEmpty
                          ? null
                          : contact.outPathHex,
                    ),
                  ContactFactRow(
                    label: strings.lastModifiedLabel,
                    value: contact.lastmod == 0
                        ? '—'
                        : formatDateTime(
                            DateTime.fromMillisecondsSinceEpoch(
                              contact.lastmod * 1000,
                            ),
                          ),
                  ),
                  ContactFactRow(
                    label: strings.publicKeyLabel,
                    value: contact.publicKeyHex,
                    monospace: true,
                    copyValue: contact.publicKeyHex,
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.lg),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  0,
                  MeshbaseSpace.gutter,
                  0,
                ),
                child: OutlinedButton.icon(
                  onPressed: () => _resetPath(context, contact),
                  icon: const Icon(Icons.link_off),
                  label: Text(strings.resetPathAction),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.md,
                  MeshbaseSpace.gutter,
                  0,
                ),
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: context.palette.danger,
                  ),
                  onPressed: () => _confirmRemove(context, contact),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(strings.removeContactAction),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tool(IconData icon, String title, VoidCallback? onTap) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      enabled: onTap != null,
      onTap: onTap,
    );
  }

  Future<void> _edit(BuildContext context, ContactView contact) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            ContactEditPage(controller: controller!, contact: contact),
      ),
    );
    if (saved == true && context.mounted)
      _snack(context, strings.changeApplied);
  }

  Future<void> _editLocalName(BuildContext context, ContactView contact) async {
    final radio = controller;
    if (radio == null) return;
    final text = await promptText(
      context,
      title: strings.localNameLabel,
      initial: contact.localName,
      helper: strings.localNameHint,
    );
    if (text == null || !context.mounted) return;
    if (utf8.encode(text.trim()).length > 31) {
      _snack(context, strings.invalidValue);
      return;
    }
    await radio.setContactLocalName(contact.id, text);
    if (context.mounted) _snack(context, strings.localNameSaved);
  }

  Future<void> _editNodeName(BuildContext context, ContactView contact) async {
    final radio = controller;
    if (radio == null) return;
    final text = await promptText(
      context,
      title: strings.nodeNameLabel,
      initial: contact.name,
      helper: strings.nodeNameSaveHint,
    );
    if (text == null || !context.mounted) return;
    final name = text.trim();
    if (name.isEmpty || utf8.encode(name).length > 31) {
      _snack(context, strings.invalidValue);
      return;
    }
    try {
      await radio.updateContact(radio.contactFrameFor(contact, name: name));
      if (context.mounted) _snack(context, strings.nodeNameSaved);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  void _openThread(BuildContext context, ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ThreadRoute(
          model: model,
          threadKey: contact.key,
          controller: controller,
        ),
      ),
    );
  }

  Future<void> _refresh(BuildContext context, ContactView contact) async {
    final radio = controller!;
    await _guard(context, () async {
      await radio.refreshContact(contact.id);
      if (context.mounted) _snack(context, strings.changeApplied);
    });
  }

  Future<void> _resetPath(BuildContext context, ContactView contact) async {
    final radio = controller;
    if (radio == null || model.connection != RadioConnection.connected) {
      model.resetPath(contact.id);
      return;
    }
    await _guard(context, () async {
      await radio.resetContactPath(bytesFromHex(contact.publicKeyHex));
      if (context.mounted) _snack(context, strings.commandSent);
    });
  }

  Future<void> _confirmRemove(BuildContext context, ContactView contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(strings.removeContactConfirmTitle),
        content: Text(strings.removeContactConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.removeAction),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    final radio = controller;
    if (radio != null && model.connection == RadioConnection.connected) {
      await _guard(context, () async {
        await radio.removeContact(bytesFromHex(contact.publicKeyHex));
      });
    } else {
      model.removeContact(contact.id);
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  Future<void> _requestTelemetry(
    BuildContext context,
    ContactView contact,
  ) async {
    final radio = controller!;
    final prefix = contact.publicKeyPrefix;
    await _guard(context, () async {
      final event = await _sendAndWait<TelemetryReceived>(
        radio,
        () => radio.requestTelemetry(bytesFromHex(contact.publicKeyHex)),
        (TelemetryReceived e) => hexOf(e.response.pubkeyPrefix) == prefix,
      );
      if (!context.mounted) return;
      String body;
      var fields = const <ResultField>[];
      try {
        final lines = telemetryLines(parseCayenneLpp(event.response.data));
        body = lines.isEmpty ? strings.telemetryEmpty : lines.join('\n');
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
      await _showResult(
        context,
        strings.telemetryTitle,
        body,
        contact: contact,
        fields: fields,
      );
    });
  }

  Future<void> _tracePath(BuildContext context, ContactView contact) async {
    final radio = controller!;
    await _guard(context, () async {
      final identity = model.device?.publicKeyHex;
      final event = await radio.tracePath(contact);
      if (identity != null && model.device?.publicKeyHex == identity) {
        try {
          await FieldTrace.save(
            await FieldStore.open(),
            identity,
            contact.displayName,
            event.data,
          );
        } on Object {
          if (context.mounted)
            _snack(
              context,
              strings.contactDetailTraceReceivedLocalHistoryCouldNot,
            );
        }
      }
      if (!context.mounted) return;
      final data = event.data;
      final snrs = data.hopSnrs
          .map((double snr) => strings.contactDetailDB(snr.toStringAsFixed(2)))
          .join(', ');
      await _showResult(
        context,
        strings.tracePathAction,
        strings.contactDetailSNRDB(
          strings.traceHopsLabel,
          data.hopCount,
          hexOrDash(hexOf(data.pathHashes)),
          snrs.isEmpty ? '—' : snrs,
          strings.traceFinalLabel,
          data.snrToNode.toStringAsFixed(2),
        ),
        contact: contact,
      );
    });
  }

  static Future<void> showPathDiscovery(
    BuildContext context,
    RadioController radio,
    ContactView contact,
  ) async {
    final prefix = contact.publicKeyPrefix;
    await _guard(context, () async {
      final event = await _sendAndWait<PathDiscovered>(
        radio,
        () => radio.discoverPath(bytesFromHex(contact.publicKeyHex)),
        (PathDiscovered e) => hexOf(e.response.pubkeyPrefix) == prefix,
      );
      if (!context.mounted) return;
      final response = event.response;
      final apply = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(strings.pathDiscoveryAction),
          content: SelectableText(
            '${strings.pathOutLabel}: '
            '${hexOrDash(hexOf(response.outPath))}\n'
            '${strings.pathInLabel}: ${hexOrDash(hexOf(response.inPath))}',
            style: const TextStyle(fontFamily: 'monospace'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.cancelAction),
            ),
            if (response.outPath.isNotEmpty)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(strings.applyPathAction),
              ),
          ],
        ),
      );
      if (apply == true) {
        await radio.applyDiscoveredPath(contact, response);
        if (context.mounted) _snack(context, strings.pathApplied);
      }
    });
  }

  Future<void> _showAdvertPath(
    BuildContext context,
    ContactView contact,
  ) async {
    final radio = controller!;
    await _guard(context, () async {
      final path = await radio.getAdvertPath(
        bytesFromHex(contact.publicKeyHex),
      );
      if (!context.mounted) return;
      await _showResult(
        context,
        strings.advertPathAction,
        '${strings.advertPathReceivedLabel}: ${path.receivedAt}\n'
        '${hexOrDash(hexOf(path.path))}',
        contact: contact,
      );
    });
  }

  Future<void> _requestStatus(BuildContext context, ContactView contact) async {
    final radio = controller!;
    final prefix = contact.publicKeyPrefix;
    await _guard(context, () async {
      final event = await _sendAndWait<StatusReceived>(
        radio,
        () => radio.requestStatus(bytesFromHex(contact.publicKeyHex)),
        (StatusReceived e) => hexOf(e.response.pubkeyPrefix) == prefix,
      );
      if (!context.mounted) return;
      await _showResult(
        context,
        strings.responseTitle,
        _asText(event.response.data),
        contact: contact,
      );
    });
  }

  Future<void> _login(BuildContext context, ContactView contact) async {
    final radio = controller!;
    await loginToNode(context, radio, contact);
  }

  Future<void> _logout(BuildContext context, ContactView contact) async {
    final radio = controller!;
    await _guard(context, () async {
      await radio.logout(bytesFromHex(contact.publicKeyHex));
      if (context.mounted) _snack(context, strings.loggedOut);
    });
  }

  Future<void> _openCli(BuildContext context, ContactView contact) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => CliTranscriptPage(
          model: model,
          contactId: contact.id,
          controller: controller,
        ),
      ),
    );
  }

  Future<void> _binaryRequest(BuildContext context, ContactView contact) async {
    final radio = controller!;
    final text = await promptText(
      context,
      title: strings.binaryAction,
      hint: strings.dataHexHint,
    );
    if (text == null || !context.mounted) return;
    final data = parseAnyHexBytes(text);
    if (data == null) {
      _snack(context, strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      final sent = await radio.sendBinaryRequest(
        pubkey: bytesFromHex(contact.publicKeyHex),
        data: data,
      );
      final event = await _event<BinaryReceived>(
        radio,
        (BinaryReceived e) => e.response.tag == sent.expectedAck,
        sent.estimatedTimeoutMs,
      );
      if (!context.mounted) return;
      await _showResult(
        context,
        strings.responseTitle,
        _asText(event.response.data),
        contact: contact,
      );
    });
  }

  Future<void> _anonymousRequest(
    BuildContext context,
    ContactView contact,
  ) async {
    final radio = controller!;
    final text = await promptText(
      context,
      title: strings.anonAction,
      hint: strings.dataHexHint,
    );
    if (text == null || !context.mounted) return;
    final data = parseAnyHexBytes(text);
    if (data == null || data.length > 132) {
      _snack(context, strings.invalidValue);
      return;
    }
    await _guard(context, () async {
      final sent = await radio.sendAnonymousRequest(
        pubkey: bytesFromHex(contact.publicKeyHex),
        data: data,
      );
      final event = await _event<BinaryReceived>(
        radio,
        (BinaryReceived e) => e.response.tag == sent.expectedAck,
        sent.estimatedTimeoutMs,
      );
      if (!context.mounted) return;
      await _showResult(
        context,
        strings.responseTitle,
        _asText(event.response.data),
        contact: contact,
      );
    });
  }

  Future<void> _share(BuildContext context, ContactView contact) async {
    final radio = controller!;
    await _guard(context, () async {
      await radio.shareContact(bytesFromHex(contact.publicKeyHex));
      if (context.mounted) _snack(context, strings.sharedAction);
    });
  }

  Future<void> _export(BuildContext context, ContactView contact) async {
    final radio = controller!;
    await _guard(context, () async {
      final packet = await radio.exportContact(
        bytesFromHex(contact.publicKeyHex),
      );
      if (!context.mounted) return;
      await _showResult(
        context,
        strings.exportedContactTitle,
        hexOrDash(hexOf(packet)),
        contact: contact,
      );
    });
  }

  static Duration _eventTimeout(int estimatedTimeoutMs) => Duration(
    milliseconds: estimatedTimeoutMs > 0 ? estimatedTimeoutMs : 5000,
  );

  Future<T> _event<T extends RadioEvent>(
    RadioController radio,
    bool Function(T event) test,
    int timeoutMs,
  ) => radio.events
      .where((RadioEvent e) => e is T)
      .cast<T>()
      .firstWhere(test)
      .timeout(_eventTimeout(timeoutMs));

  static Future<T> _sendAndWait<T extends RadioEvent>(
    RadioController radio,
    Future<SentInfo> Function() send,
    bool Function(T event) test,
  ) async {
    final completer = Completer<T>();
    late StreamSubscription<RadioEvent> subscription;
    subscription = radio.events.listen((RadioEvent e) {
      if (e is T && test(e) && !completer.isCompleted) {
        completer.complete(e);
      }
    });
    try {
      final sent = await send();
      return await completer.future.timeout(
        _eventTimeout(sent.estimatedTimeoutMs),
      );
    } finally {
      // Not awaited: a pre-completed cancel future created outside the test
      // zone stalls fake-async widget tests, and the subscription is dead
      // either way.
      unawaited(subscription.cancel());
    }
  }

  static Future<void> _guard(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on TimeoutException {
      if (context.mounted) _snack(context, strings.noResponse);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showResult(
    BuildContext context,
    String action,
    String body, {
    required ContactView contact,
    List<ResultField> fields = const <ResultField>[],
  }) {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return showResultSheet(
      context,
      title:
          '${contact.name} · $action · '
          '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
      transcript: body,
      fields: fields,
    );
  }

  String _asText(List<int> data) {
    try {
      final text = utf8.decode(data);
      final printable = text.runes.every(
        (int r) => r == 10 || r == 13 || (r >= 32 && r != 127),
      );
      if (printable && text.isNotEmpty) return text;
    } on FormatException {
      // Not UTF-8; fall through to hex.
    }
    return hexOrDash(hexOf(data));
  }
}

/// A compact labelled fact in the contact details card. The label and value
/// share a line when they fit; otherwise the value wraps below the label.
/// [copyValue] adds a 48 dp copy action and makes the value selectable.
/// [trailing] holds an edit action with the same minimum touch target.
class ContactFactRow extends StatelessWidget {
  const ContactFactRow({
    required this.label,
    required this.value,
    this.caption,
    this.monospace = false,
    this.copyValue,
    this.trailing,
    super.key,
  });

  final String label;
  final String value;

  /// Explains where a radio-reported value came from.
  final String? caption;
  final bool monospace;

  /// Raw value copied without display grouping; null hides the copy action.
  final String? copyValue;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final display = monospace ? groupedHexForDisplay(value) : value;
    final copy = copyValue;
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      color: context.palette.textPrimary,
      fontFamily: monospace ? 'monospace' : null,
      fontSize: monospace ? 13 : null,
    );
    final hasAction = trailing != null || (copy != null && copy.isNotEmpty);
    final valueText = copy != null
        ? Semantics(
            label: '$label: $display',
            excludeSemantics: true,
            child: SelectableText(display, style: valueStyle),
          )
        : Text(display, style: valueStyle);
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        MeshbaseSpace.lg,
        MeshbaseSpace.xs,
        hasAction ? MeshbaseSpace.xs : MeshbaseSpace.lg,
        MeshbaseSpace.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: MeshbaseSpace.md,
                    runSpacing: MeshbaseSpace.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.palette.textSecondary,
                        ),
                      ),
                      if (display.isNotEmpty) valueText,
                    ],
                  ),
                  if (caption != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      caption!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.palette.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          ?trailing,
          if (copy != null && copy.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.copy, size: 18),
              tooltip: strings.copyFieldValue(label),
              constraints: const BoxConstraints(
                minWidth: MeshbaseTarget.minSize,
                minHeight: MeshbaseTarget.minSize,
              ),
              onPressed: () => copyRawValue(context, copy),
            ),
        ],
      ),
    );
  }
}
