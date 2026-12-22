import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../settings/input_dialog.dart';

/// Adds a contact by public key or edits an existing contact's whole frame
/// (`CMD_ADD_UPDATE_CONTACT` — the firmware has no flag/path-only command).
class ContactEditPage extends StatefulWidget {
  const ContactEditPage({
    required this.controller,
    this.contact,
    this.initialPubkeyHex = '',
    this.initialName = '',
    this.initialType,
    super.key,
  });

  final RadioController controller;
  final ContactView? contact;

  /// Add-form prefill (ignored when editing [contact]): a scan answer knows
  /// the node's public key and advertised node type but never its name.
  final String initialPubkeyHex;
  final String initialName;
  final ContactType? initialType;

  @override
  State<ContactEditPage> createState() => _ContactEditPageState();
}

class _ContactEditPageState extends State<ContactEditPage> {
  late final TextEditingController _name = TextEditingController(
    text: widget.contact?.name ?? widget.initialName,
  );
  late final TextEditingController _localName = TextEditingController(
    text: widget.contact?.localName ?? '',
  );
  late final TextEditingController _pubkey = TextEditingController(
    text: widget.contact?.publicKeyHex ?? widget.initialPubkeyHex,
  );
  late final TextEditingController _path = TextEditingController(
    text: widget.contact?.outPathHex ?? '',
  );
  late ContactType _type =
      widget.contact?.type == null ||
          widget.contact!.type == ContactType.unknown
      ? (widget.initialType == null || widget.initialType == ContactType.unknown
            ? ContactType.chat
            : widget.initialType!)
      : widget.contact!.type;
  late bool _favourite = widget.contact?.favourite ?? false;
  late bool _telemetryBase = widget.contact?.telemetryBaseAllowed ?? false;
  late bool _telemetryLocation =
      widget.contact?.telemetryLocationAllowed ?? false;
  late bool _telemetryEnvironment =
      widget.contact?.telemetryEnvironmentAllowed ?? false;
  late bool _remoteCli = widget.contact?.remoteCliAllowed ?? false;
  late bool _pathUnknown = widget.contact?.pathUnknown ?? true;
  late int _hashSize = widget.contact?.pathHashSize ?? 1;
  bool _saving = false;
  ContactView? _savedRadio;
  String? _error;

  bool get _isEdit => widget.contact != null;

  @override
  void dispose() {
    _name.dispose();
    _localName.dispose();
    _pubkey.dispose();
    _path.dispose();
    super.dispose();
  }

  int get _flags =>
      (_favourite ? 0x01 : 0) |
      (_telemetryBase ? 0x02 : 0) |
      (_telemetryLocation ? 0x04 : 0) |
      (_telemetryEnvironment ? 0x08 : 0) |
      (_remoteCli ? 0x10 : 0);

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    final localName = _localName.text.trim();
    if (name.isEmpty ||
        utf8.encode(name).length > 31 ||
        (_isEdit && utf8.encode(localName).length > 31)) {
      setState(() => _error = strings.invalidValue);
      return;
    }
    List<int>? pubkey;
    if (!_isEdit) {
      pubkey = parseHexBytes(_pubkey.text, length: 32);
      if (pubkey == null) {
        setState(() => _error = strings.invalidValue);
        return;
      }
    }
    var outPathLen = 0xFF;
    var pathHex = '';
    if (!_pathUnknown) {
      final clean = _path.text.replaceAll(RegExp(r'\s+'), '');
      if (clean.isEmpty) {
        outPathLen = (_hashSize - 1) << 6;
        pathHex = '';
      } else {
        final bytes = parseAnyHexBytes(clean);
        if (bytes == null ||
            bytes.length % _hashSize != 0 ||
            bytes.length > 64) {
          setState(() => _error = strings.invalidValue);
          return;
        }
        final count = bytes.length ~/ _hashSize;
        if (count > 63) {
          setState(() => _error = strings.invalidValue);
          return;
        }
        outPathLen = ((_hashSize - 1) << 6) | count;
        pathHex = hexOfBytes(bytes);
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    var savingAlias = false;
    final controller = widget.controller;
    try {
      if (_isEdit) {
        final existing = _savedRadio ?? widget.contact!;
        final radioChanged =
            name != existing.name ||
            _flags != existing.flags ||
            _type != existing.type ||
            outPathLen != existing.outPathLen ||
            pathHex != existing.outPathHex;
        if (radioChanged) {
          await controller.updateContact(
            controller.contactFrameFor(
              existing,
              flags: _flags,
              outPathLen: outPathLen,
              outPathHex: pathHex,
              type: _type,
              name: name,
            ),
          );
          // The radio refresh has committed. Base any later edit on that
          // read-back, even if saving the app-only name now fails.
          _savedRadio = controller.model.contactById(existing.id);
        }
        if (localName != existing.localName) {
          savingAlias = true;
          await controller.setContactLocalName(existing.id, localName);
        }
      } else {
        final pathBytes = <int>[
          ...bytesFromHex(pathHex),
          ...List<int>.filled(64, 0),
        ].sublist(0, 64);
        final contact = Contact(
          pubkey: Uint8List.fromList(pubkey!),
          type: switch (_type) {
            ContactType.chat => 1,
            ContactType.repeater => 2,
            ContactType.roomServer => 3,
            ContactType.sensor => 4,
            ContactType.unknown => 0,
          },
          flags: _flags,
          outPathLen: outPathLen,
          outPath: Uint8List.fromList(pathBytes),
          name: name,
          lastAdvertTimestamp: 0,
          latE6: 0,
          lonE6: 0,
          lastmod: 0,
        );
        await widget.controller.updateContact(contact);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = savingAlias && _savedRadio != null
              ? strings.contactPartialSave
              : describeError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(
          _isEdit ? strings.editContactAction : strings.addContactTitle,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (_isEdit) ...<Widget>[
            TextField(
              enabled: !_saving,
              controller: _name,
              decoration: InputDecoration(
                labelText: strings.nodeNameLabel,
                helperText: strings.nodeNameSaveHint,
              ),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            TextField(
              enabled: !_saving,
              controller: _localName,
              decoration: InputDecoration(
                labelText: strings.localNameLabel,
                helperText: strings.localNameHint,
              ),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
          ],
          if (!_isEdit) ...<Widget>[
            TextField(
              enabled: !_saving,
              controller: _name,
              decoration: InputDecoration(labelText: strings.contactNameHint),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
          ],
          TextField(
            controller: _pubkey,
            enabled: !_saving && !_isEdit,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: strings.publicKeyLabel,
              hintText: strings.publicKeyHexHint,
            ),
          ),
          const SizedBox(height: MeshbaseSpace.lg),
          DropdownButtonFormField<ContactType>(
            isExpanded: true,
            initialValue: _type,
            decoration: InputDecoration(labelText: strings.contactType),
            items: <DropdownMenuItem<ContactType>>[
              DropdownMenuItem(
                value: ContactType.chat,
                child: Text(strings.mapChatLabel),
              ),
              DropdownMenuItem(
                value: ContactType.repeater,
                child: Text(strings.mapRepeaterLabel),
              ),
              DropdownMenuItem(
                value: ContactType.roomServer,
                child: Text(strings.mapRoomServerLabel),
              ),
              DropdownMenuItem(
                value: ContactType.sensor,
                child: Text(strings.mapSensorLabel),
              ),
            ],
            onChanged: _saving
                ? null
                : (ContactType? value) {
                    if (value != null) setState(() => _type = value);
                  },
          ),
          _FormLabel(strings.contactFlagsSection),
          MeshCard(
            margin: EdgeInsets.zero,
            children: <Widget>[
              SwitchListTile(
                title: Text(strings.favouriteLabel),
                value: _favourite,
                onChanged: _saving
                    ? null
                    : (bool v) => setState(() => _favourite = v),
              ),
              SwitchListTile(
                title: Text(strings.telemetryBaseLabel),
                value: _telemetryBase,
                onChanged: _saving
                    ? null
                    : (bool v) => setState(() => _telemetryBase = v),
              ),
              SwitchListTile(
                title: Text(strings.telemetryLocationLabel),
                value: _telemetryLocation,
                onChanged: _saving
                    ? null
                    : (bool v) => setState(() => _telemetryLocation = v),
              ),
              SwitchListTile(
                title: Text(strings.telemetryEnvironmentLabel),
                value: _telemetryEnvironment,
                onChanged: _saving
                    ? null
                    : (bool v) => setState(() => _telemetryEnvironment = v),
              ),
              SwitchListTile(
                title: Text(strings.remoteCliLabel),
                value: _remoteCli,
                onChanged: _saving
                    ? null
                    : (bool v) => setState(() => _remoteCli = v),
              ),
            ],
          ),
          _FormLabel(strings.pathSection),
          MeshCard(
            margin: EdgeInsets.zero,
            children: <Widget>[
              SwitchListTile(
                title: Text(strings.pathUnknownLabel),
                value: _pathUnknown,
                onChanged: _saving
                    ? null
                    : (bool v) => setState(() => _pathUnknown = v),
              ),
            ],
          ),
          const SizedBox(height: MeshbaseSpace.md),
          if (!_pathUnknown) ...<Widget>[
            TextField(
              enabled: !_saving,
              controller: _path,
              decoration: InputDecoration(
                labelText: strings.pathHexLabel,
                helperText: strings.pathHexHint,
              ),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: _hashSize,
              decoration: InputDecoration(labelText: strings.pathHashSizeLabel),
              items: <DropdownMenuItem<int>>[
                DropdownMenuItem(
                  value: 1,
                  child: Text(strings.contactEdit1Byte),
                ),
                DropdownMenuItem(
                  value: 2,
                  child: Text(strings.contactEdit2Bytes),
                ),
                DropdownMenuItem(
                  value: 3,
                  child: Text(strings.contactEdit3Bytes),
                ),
              ],
              onChanged: _saving
                  ? null
                  : (int? value) {
                      if (value != null) setState(() => _hashSize = value);
                    },
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: MeshbaseSpace.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
              child: StatusBanner(
                text: _error!,
                icon: Icons.error_outline,
                tone: BannerTone.danger,
              ),
            ),
          ],
          const SizedBox(height: MeshbaseSpace.xl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(strings.saveAction),
          ),
        ],
      ),
    );
  }
}

/// A section label inside a padded form, in the accent colour.
class _FormLabel extends StatelessWidget {
  const _FormLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MeshbaseSpace.xs,
        MeshbaseSpace.xl,
        MeshbaseSpace.xs,
        MeshbaseSpace.sm,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: context.palette.accent, letterSpacing: 0.6),
      ),
    );
  }
}
