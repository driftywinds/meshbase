import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../app/widgets/adaptive_title.dart';
import '../../core/app_model.dart';
import '../../core/contact_qr.dart';
import '../../core/strings.dart';

/// MeshCore docs/qr_codes.md contact types. Never send local aliases, notes,
/// positions, paths or credentials. Cards need to fit in a single message.
String? contactLink(ContactView contact, int budget) {
  final type = switch (contact.type) {
    ContactType.chat => 1,
    ContactType.repeater => 2,
    ContactType.roomServer => 3,
    ContactType.sensor => 4,
    ContactType.unknown => null,
  };
  if (type == null) return null;
  try {
    final uri = buildContactQrUri(
      name: contact.claimedNodeName,
      publicKeyHex: contact.publicKeyHex,
      type: type,
    );
    return utf8.encode(uri).length <= budget ? uri : null;
  } on ArgumentError {
    return null;
  }
}

class ShareContactPicker extends StatefulWidget {
  const ShareContactPicker({
    super.key,
    required this.contacts,
    required this.destination,
    required this.budget,
  });
  final List<ContactView> contacts;
  final String destination;
  final int budget;
  @override
  State<ShareContactPicker> createState() => _ShareContactPickerState();
}

class _ShareContactPickerState extends State<ShareContactPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final matches = widget.contacts
        .where(
          (c) => [
            c.displayName,
            c.claimedNodeName,
            c.publicKeyHex,
          ].any((s) => s.toLowerCase().contains(query)),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.shareContactAction)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: strings.shareContactPickerNameOrPublicKey,
                ),
                onChanged: (value) =>
                    setState(() => query = value.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(child: Text(strings.mapSearchNoResults))
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final contact = matches[index];
                        final uri = contactLink(contact, widget.budget);
                        return ListTile(
                          enabled: uri != null,
                          title: Text(contact.displayName),
                          subtitle: Text(
                            uri == null
                                ? strings
                                      .shareContactPickerUnavailableAsASingleContactCard
                                : '${contact.typeLabel} · ${contact.publicKeyPrefix}',
                          ),
                          onTap: uri == null
                              ? null
                              : () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (dialog) => AlertDialog(
                                      scrollable: true,
                                      title: Text(
                                        strings.shareContactPickerSendTo(
                                          widget.destination,
                                        ),
                                      ),
                                      content: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${contact.claimedNodeName} · ${contact.typeLabel}',
                                          ),
                                          const SizedBox(height: 12),
                                          SelectableText(contact.publicKeyHex),
                                          const SizedBox(height: 16),
                                          Text(
                                            strings
                                                .shareContactPickerThisSharesTheRadioNameType,
                                          ),
                                        ],
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dialog),
                                          child: Text(strings.cancelAction),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(dialog, true),
                                          child: Text(strings.sendAction),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true && context.mounted)
                                    Navigator.pop(context, uri);
                                },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
