import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/radio/lora_scan.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../contacts/contact_detail_page.dart';
import '../contacts/contact_edit_page.dart';
import '../map/map_markers.dart';
import '../map/map_page.dart';

/// Reusable entry point for the LoRa nearby scan screen.
///
/// The universal main-tab toolbar will call this for its optional scan icon
/// (issue #121). It is deliberately not wired into any app bar here.
Future<void> openLoraScan(
  BuildContext context, {
  required AppModel model,
  RadioController? controller,
  TileProvider? mapTileProvider,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => LoraScanPage(
        model: model,
        controller: controller,
        mapTileProvider: mapTileProvider,
      ),
    ),
  );
}

/// On-demand zero-hop discovery scan with two separate lists: live answers
/// from this request, and contact-backed nodes heard through their last advert.
class LoraScanPage extends StatelessWidget {
  const LoraScanPage({
    required this.model,
    this.controller,
    this.mapTileProvider,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  /// Test seam forwarded to a pushed [MapPage]; production uses the default
  /// network tile provider.
  final TileProvider? mapTileProvider;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final session = controller?.loraScan;
    final listenable = session == null
        ? model
        : Listenable.merge(<Listenable>[model, session]);
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.loraScanTitle)),
      body: ListenableBuilder(
        listenable: listenable,
        builder: (BuildContext context, Widget? _) => _LoraScanBody(
          model: model,
          controller: controller,
          session: session,
          mapTileProvider: mapTileProvider,
        ),
      ),
    );
  }
}

class _LoraScanBody extends StatelessWidget {
  const _LoraScanBody({
    required this.model,
    required this.controller,
    required this.session,
    this.mapTileProvider,
  });

  final AppModel model;
  final RadioController? controller;
  final LoraScanSession? session;
  final TileProvider? mapTileProvider;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final phase = session?.phase ?? LoraScanPhase.idle;
    final scanning = session?.isScanning ?? false;
    final answers = session?.answers ?? const <LoraScanAnswer>[];
    final connected = model.connection == RadioConnection.connected;
    final connecting = model.connection == RadioConnection.connecting;
    final device = model.device;
    final supported = device != null && device.supports(8);
    final canStart = controller != null && connected && supported && !scanning;
    final recent = recentlyHeardContacts(model.contacts, answers);

    return ListView(
      padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
      children: <Widget>[
        if (!connected)
          StatusBanner(
            text: connecting
                ? strings.loraScanConnecting
                : strings.loraScanDisconnected,
            icon: Icons.bluetooth_disabled,
            tone: BannerTone.warning,
          )
        else if (device == null)
          StatusBanner(
            text: strings.loraScanDeviceUnknown,
            icon: Icons.info_outline,
            tone: BannerTone.warning,
          )
        else if (!supported)
          StatusBanner(
            text: strings.loraScanUnsupported,
            icon: Icons.system_update_alt,
            tone: BannerTone.warning,
          )
        else if (phase == LoraScanPhase.failed)
          StatusBanner(
            text: session?.error ?? strings.loraScanFailed,
            icon: Icons.error_outline,
            tone: BannerTone.danger,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.gutter,
            MeshbaseSpace.md,
            MeshbaseSpace.gutter,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                strings.loraScanIntro,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.textSecondary,
                ),
              ),
              const SizedBox(height: MeshbaseSpace.md),
              if (scanning) ...<Widget>[
                const LinearProgressIndicator(),
                const SizedBox(height: MeshbaseSpace.sm),
                Text(
                  strings.loraScanScanning,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: MeshbaseSpace.sm),
                OutlinedButton.icon(
                  key: const ValueKey<String>('lora-scan-cancel'),
                  onPressed: () => controller?.cancelLoraScan(),
                  icon: const Icon(Icons.close, size: 18),
                  label: Text(strings.loraScanCancel),
                ),
              ] else ...<Widget>[
                FilledButton.icon(
                  key: const ValueKey<String>('lora-scan-start'),
                  onPressed: canStart
                      ? () => unawaited(controller!.startLoraScan())
                      : null,
                  icon: const Icon(Icons.radar),
                  label: Text(
                    phase == LoraScanPhase.idle
                        ? strings.loraScanStart
                        : strings.loraScanAgain,
                  ),
                ),
                if (phase == LoraScanPhase.cancelled) ...<Widget>[
                  const SizedBox(height: MeshbaseSpace.sm),
                  Text(
                    strings.loraScanCancelled,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                ] else if (phase == LoraScanPhase.finished) ...<Widget>[
                  const SizedBox(height: MeshbaseSpace.sm),
                  Text(
                    strings.loraScanFinished,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        SectionHeader(strings.loraScanAnsweredTitle),
        _note(context, strings.loraScanAnsweredNote),
        if (answers.isEmpty)
          _hint(context, _answeredEmptyText(phase))
        else
          MeshCard(
            children: <Widget>[
              for (final answer in answers) _answeredRow(context, answer),
            ],
          ),
        SectionHeader(strings.loraScanRecentlyHeardTitle),
        _note(context, strings.loraScanRecentlyHeardNote),
        if (recent.isEmpty)
          _hint(context, strings.loraScanRecentlyHeardEmpty)
        else
          MeshCard(
            children: <Widget>[
              for (final contact in recent) _heardRow(context, contact),
            ],
          ),
      ],
    );
  }

  String _answeredEmptyText(LoraScanPhase phase) => switch (phase) {
    LoraScanPhase.idle => strings.loraScanAnsweredIdle,
    LoraScanPhase.scanning => strings.loraScanAnsweredWaiting,
    LoraScanPhase.cancelled => strings.loraScanAnsweredCancelled,
    LoraScanPhase.finished => strings.loraScanAnsweredEmpty,
    LoraScanPhase.failed => strings.loraScanAnsweredFailed,
  };

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      MeshbaseSpace.gutter + MeshbaseSpace.xs,
      MeshbaseSpace.xs,
      MeshbaseSpace.gutter,
      MeshbaseSpace.xs,
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: context.palette.textSecondary),
    ),
  );

  Widget _hint(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      MeshbaseSpace.gutter + MeshbaseSpace.xs,
      MeshbaseSpace.sm,
      MeshbaseSpace.gutter,
      MeshbaseSpace.sm,
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: context.palette.textSecondary),
    ),
  );

  Widget _answeredRow(BuildContext context, LoraScanAnswer answer) {
    final contact = contactForScanAnswer(model.contacts, answer);
    final hasContact = contact != null;
    final hasMarker =
        contact != null && isPlausibleMapPosition(contact.latE6, contact.lonE6);
    final canAdd = contact == null && controller != null && answer.hasFullKey;
    return _AnsweredRow(
      answer: answer,
      contact: contact,
      onOpenContact: hasContact ? () => _openContact(context, contact) : null,
      onAddContact: canAdd ? () => _addContact(context, answer) : null,
      onShowOnMap: hasMarker ? () => _openMap(context, contact) : null,
    );
  }

  Widget _heardRow(BuildContext context, ContactView contact) {
    final hasMarker = isPlausibleMapPosition(contact.latE6, contact.lonE6);
    return _HeardRow(
      contact: contact,
      onOpenContact: () => _openContact(context, contact),
      onShowOnMap: hasMarker ? () => _openMap(context, contact) : null,
    );
  }

  void _openContact(BuildContext context, ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactDetailPage(
          model: model,
          contactId: contact.id,
          controller: controller,
        ),
      ),
    );
  }

  Future<void> _addContact(BuildContext context, LoraScanAnswer answer) async {
    final radio = controller;
    if (radio == null) return;
    final nodeType = contactTypeForNodeType(answer.nodeType);
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => ContactEditPage(
          controller: radio,
          initialPubkeyHex: answer.keyHex,
          initialName: '',
          initialType: nodeType == ContactType.unknown ? null : nodeType,
        ),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.changeApplied)));
    }
  }

  void _openMap(BuildContext context, ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => MapPage(
          model: model,
          controller: controller,
          tileProvider: mapTileProvider,
          initialMarkerId: contact.id,
        ),
      ),
    );
  }
}

class _AnsweredRow extends StatelessWidget {
  const _AnsweredRow({
    required this.answer,
    required this.contact,
    required this.onOpenContact,
    required this.onAddContact,
    required this.onShowOnMap,
  });

  final LoraScanAnswer answer;
  final ContactView? contact;
  final VoidCallback? onOpenContact;
  final VoidCallback? onAddContact;
  final VoidCallback? onShowOnMap;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final current = contact;
    final hasContact = current != null;
    final canAdd = onAddContact != null;
    // The row's metrics are secondary text; keep them quiet beside the name.
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.palette.textSecondary,
    );
    final path = answer.pathLength == 0
        ? strings.loraScanDirectPath
        : strings.loraScanPathLength(answer.pathLength);
    return ListTile(
      key: ValueKey<String>('lora-scan-answer-${answer.identityHex}'),
      leading: MeshAvatar(
        seed: hasContact ? current.displayName : answer.publicKeyPrefix,
        icon: _nodeTypeIcon(answer.nodeType),
      ),
      title: Text(
        hasContact ? current.displayName : strings.loraScanUnknownNode,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!hasContact)
            Text(
              answer.publicKeyPrefix,
              style: muted?.copyWith(fontFamily: 'monospace'),
            ),
          Text(
            strings.loraScanRSSI(
              scanNodeTypeLabel(answer.nodeType),
              strings.loraScanRssi(answer.rssi),
            ),
            style: muted,
          ),
          Text(
            strings.loraScanLocalSNRRemoteSNR(
              strings.loraScanSnr(answer.localSnr),
              strings.loraScanSnr(answer.remoteSnr),
            ),
            style: muted,
          ),
          Text(path, style: muted),
          if (answer.isPrefixOnly)
            Text(
              strings.loraScanPrefixOnly,
              style: muted?.copyWith(color: context.palette.warning),
            ),
        ],
      ),
      trailing: onShowOnMap != null
          ? IconButton(
              key: ValueKey<String>(
                'lora-scan-answer-map-${answer.identityHex}',
              ),
              tooltip: strings.loraScanShowOnMapTooltip,
              icon: const Icon(Icons.map_outlined),
              onPressed: onShowOnMap,
            )
          : hasContact
          ? const Icon(Icons.chevron_right)
          : canAdd
          ? const Icon(Icons.person_add_alt_1)
          : null,
      onTap: hasContact ? onOpenContact : onAddContact,
    );
  }
}

class _HeardRow extends StatelessWidget {
  const _HeardRow({
    required this.contact,
    required this.onOpenContact,
    required this.onShowOnMap,
  });

  final ContactView contact;
  final VoidCallback onOpenContact;
  final VoidCallback? onShowOnMap;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    return ListTile(
      key: ValueKey<String>('lora-scan-heard-${contact.id}'),
      leading: MeshAvatar(
        seed: contact.displayName,
        icon: _contactTypeIcon(contact.type),
      ),
      title: Text(
        contact.displayName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${contact.typeLabel} · '
        '${strings.loraScanHeard(formatAge(contact.lastAdvert!))}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: context.palette.textSecondary,
        ),
      ),
      trailing: onShowOnMap != null
          ? IconButton(
              key: ValueKey<String>('lora-scan-heard-map-${contact.id}'),
              tooltip: strings.loraScanShowOnMapTooltip,
              icon: const Icon(Icons.map_outlined),
              onPressed: onShowOnMap,
            )
          : const Icon(Icons.chevron_right),
      onTap: onOpenContact,
    );
  }
}

/// Finds the saved contact a live answer belongs to.
///
/// It prefers a full 32-byte key match and falls back to the 8-byte prefix
/// MeshCore uses for contact lookup (`examples/simple_repeater/MyMesh.cpp:
/// 975-978`). An 8-byte prefix-only reply can still open a known contact.
ContactView? contactForScanAnswer(
  Iterable<ContactView> contacts,
  LoraScanAnswer answer,
) {
  final full = answer.hasFullKey ? answer.keyHex.toLowerCase() : null;
  final identity = answer.identityHex.toLowerCase();
  if (full != null) {
    for (final contact in contacts) {
      if (contact.publicKeyHex.toLowerCase() == full) return contact;
    }
  }
  for (final contact in contacts) {
    if (contact.publicKeyHex.toLowerCase().startsWith(identity)) return contact;
  }
  return null;
}

/// Saved contacts whose advert timestamp is known and that did not answer this
/// session, most recent advert first. They are heard from adverts, never
/// claimed as live answers.
List<ContactView> recentlyHeardContacts(
  Iterable<ContactView> contacts,
  Iterable<LoraScanAnswer> answers,
) {
  final answered = <String>{
    for (final answer in answers) answer.identityHex.toLowerCase(),
  };
  final list = <ContactView>[
    for (final contact in contacts)
      if (contact.lastAdvert != null &&
          !answered.any(
            (String identity) =>
                contact.publicKeyHex.toLowerCase().startsWith(identity),
          ))
        contact,
  ];
  list.sort(
    (ContactView a, ContactView b) => b.lastAdvert!.compareTo(a.lastAdvert!),
  );
  return list;
}

/// Maps a `DISCOVER_RESP` low-nibble node type to the app's contact type.
ContactType contactTypeForNodeType(int nodeType) => switch (nodeType) {
  AdvertType.chat => ContactType.chat,
  AdvertType.repeater => ContactType.repeater,
  AdvertType.room => ContactType.roomServer,
  AdvertType.sensor => ContactType.sensor,
  _ => ContactType.unknown,
};

String scanNodeTypeLabel(int nodeType) => switch (nodeType) {
  AdvertType.chat => strings.mapChatLabel,
  AdvertType.repeater => strings.mapRepeaterLabel,
  AdvertType.room => strings.mapRoomServerLabel,
  AdvertType.sensor => strings.mapSensorLabel,
  _ => strings.loraScanUnknownNodeType,
};

IconData _nodeTypeIcon(int nodeType) => switch (nodeType) {
  AdvertType.chat => Icons.person,
  AdvertType.repeater => Icons.cell_tower,
  AdvertType.room => Icons.forum_outlined,
  AdvertType.sensor => Icons.sensors,
  _ => Icons.device_unknown,
};

IconData? _contactTypeIcon(ContactType type) => switch (type) {
  ContactType.chat => null,
  ContactType.repeater => Icons.cell_tower,
  ContactType.roomServer => Icons.forum_outlined,
  ContactType.sensor => Icons.sensors,
  ContactType.unknown => Icons.device_unknown,
};
