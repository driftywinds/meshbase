import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../settings/input_dialog.dart';
import 'contact_detail_page.dart';

/// Nodes the user has heard or added: search, count, and rows carrying the
/// node type, last-heard age and a location marker when the advert had one.
class ContactsPage extends StatefulWidget {
  const ContactsPage({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final all = widget.model.contacts;
        final query = _query.trim().toLowerCase();
        final contacts = query.isEmpty
            ? all
            : all
                  .where(
                    (ContactView c) =>
                        c.name.toLowerCase().contains(query) ||
                        c.publicKeyPrefix.toLowerCase().contains(query),
                  )
                  .toList();

        return Scaffold(
          appBar: AppBar(title: const Text(Strings.tabContacts)),
          floatingActionButton: widget.controller == null
              ? null
              : FloatingActionButton(
                  tooltip: Strings.addContactAction,
                  onPressed: _showAddSheet,
                  child: const Icon(Icons.person_add),
                ),
          body: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  onChanged: (String value) => setState(() => _query = value),
                  decoration: const InputDecoration(
                    hintText: Strings.contactsSearchHint,
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    filled: true,
                    fillColor: MeshbaseColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(24)),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: <Widget>[
                    Text(
                      Strings.contactCount(all.length),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: MeshbaseColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: contacts.isEmpty
                    ? Center(
                        child: Text(
                          all.isEmpty
                              ? Strings.contactsEmptyTitle
                              : Strings.noContactsMatch,
                          style: const TextStyle(
                            color: MeshbaseColors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: contacts.length,
                        itemBuilder: (BuildContext context, int index) =>
                            _ContactRow(
                              contact: contacts[index],
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (BuildContext context) =>
                                      ContactDetailPage(
                                        model: widget.model,
                                        contactId: contacts[index].id,
                                        controller: widget.controller,
                                      ),
                                ),
                              ),
                            ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showAddSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: MeshbaseColors.surface,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.key),
              title: const Text(Strings.addContactAction),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _addByKey();
              },
            ),
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text(Strings.importContactAction),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _importPacket();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addByKey() async {
    final controller = widget.controller;
    if (controller == null) return;
    final keyText = await promptText(
      context,
      title: Strings.addContactAction,
      hint: Strings.publicKeyHexHint,
    );
    if (keyText == null || !mounted) return;
    final pubkey = parseHexBytes(keyText, length: 32);
    if (pubkey == null) {
      _snack(Strings.invalidValue);
      return;
    }
    final name = await promptText(context, title: Strings.contactNameHint);
    if (name == null || !mounted) return;
    if (name.isEmpty || name.codeUnits.length > 31) {
      _snack(Strings.invalidValue);
      return;
    }
    final typeText = await promptText(
      context,
      title: Strings.contactType,
      hint: Strings.contactTypeHint,
      initial: '1',
      keyboardType: TextInputType.number,
    );
    if (typeText == null || !mounted) return;
    final type = int.tryParse(typeText);
    if (type == null || type < 1 || type > 4) {
      _snack(Strings.invalidValue);
      return;
    }
    try {
      await controller.addUpdateContact(
        Contact(
          pubkey: Uint8List.fromList(pubkey),
          type: type,
          flags: 0,
          outPathLen: 0xFF,
          outPath: Uint8List(64),
          name: name,
          lastAdvertTimestamp: 0,
          latE6: 0,
          lonE6: 0,
          lastmod: 0,
        ),
      );
      _snack(Strings.changeApplied);
    } on Object catch (error) {
      _snack('$error');
    }
  }

  Future<void> _importPacket() async {
    final controller = widget.controller;
    if (controller == null) return;
    final text = await promptText(
      context,
      title: Strings.importContactTitle,
      hint: Strings.packetHexHint,
    );
    if (text == null || !mounted) return;
    final bytes = parseAnyHexBytes(text);
    if (bytes == null || bytes.length < 98) {
      _snack(Strings.invalidValue);
      return;
    }
    try {
      await controller.importContact(bytes);
      _snack(Strings.importSent);
    } on Object catch (error) {
      _snack('$error');
    }
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onTap});

  final ContactView contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: MeshbaseColors.surfaceRaised,
        foregroundColor: MeshbaseColors.textPrimary,
        child: Text(
          contact.name.trim().isEmpty
              ? '?'
              : contact.name.trim()[0].toUpperCase(),
        ),
      ),
      title: Text(contact.name),
      subtitle: Text(
        contact.pathLabel,
        style: theme.textTheme.bodySmall?.copyWith(
          color: MeshbaseColors.textSecondary,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (contact.latE6 != null && contact.lonE6 != null)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Icon(
                Icons.place_outlined,
                size: 18,
                color: MeshbaseColors.textSecondary,
              ),
            ),
          if (contact.favourite)
            const Icon(Icons.star, size: 18, color: MeshbaseColors.accent),
        ],
      ),
      onTap: onTap,
    );
  }
}
