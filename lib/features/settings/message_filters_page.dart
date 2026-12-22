import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/message_filters.dart';
import '../../core/strings.dart';
import 'input_dialog.dart';

String _reasonLabel(String reason) => switch (reason) {
  MessageFilters.blockedContact => strings.messageFiltersBlockedContact,
  MessageFilters.blockedChannelName => strings.messageFiltersBlockedChannelName,
  MessageFilters.filteredPhrase => strings.messageFiltersFilteredPhrase,
  MessageFilters.repeatedMessage => strings.messageFiltersRepeatedMessage,
  _ => reason,
};

class MessageFiltersPage extends StatefulWidget {
  const MessageFiltersPage({
    required this.store,
    required this.model,
    super.key,
  });
  final AppStore store;
  final AppModel model;
  @override
  State<MessageFiltersPage> createState() => _MessageFiltersPageState();
}

class _MessageFiltersPageState extends State<MessageFiltersPage> {
  MessageFilters? filters;
  bool busy = false, failed = false;
  bool review = false;
  List<HiddenMessage> hidden = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      failed = false;
      busy = true;
    });
    try {
      final rules = await widget.store.loadFilters();
      final items = await widget.store.hiddenMessages();
      if (mounted)
        setState(() {
          filters = rules;
          hidden = items;
        });
    } on Object {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save({
    Map<String, String>? contacts,
    Set<String>? names,
    Set<String>? phrases,
    bool? repeats,
  }) async {
    if (busy) return;
    final rules = filters!;
    final next = MessageFilters(
      contacts: contacts ?? rules.contacts,
      names: names ?? rules.names,
      phrases: phrases ?? rules.phrases,
      repeats: repeats ?? rules.repeats,
    );
    setState(() => busy = true);
    try {
      await widget.store.saveFilters(next);
      if (mounted) setState(() => filters = next);
    } on Object {
      _error(strings.messageFiltersCouldNotSaveFilters);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _error(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _add({required bool name}) async {
    final text = await promptText(
      context,
      title: name
          ? strings.messageFiltersBlockChannelName
          : strings.messageFiltersHidePhrase,
      hint: name
          ? strings.messageFiltersClaimedSenderName
          : strings.messageFiltersTextToMatch,
      autocorrect: false,
      validator: (s) => s.trim().isEmpty || s.trim().length > 80
          ? strings.messageFiltersEnter1To80Characters
          : null,
    );
    if (text == null || !mounted) return;
    final value = text.trim().toLowerCase();
    if (name) {
      await _save(names: {...filters!.names, value});
    } else {
      await _save(phrases: {...filters!.phrases, value});
    }
  }

  Future<void> _contact() async {
    final rules = filters!;
    final available = widget.model.contacts
        .where(
          (c) =>
              c.type == ContactType.chat && !rules.contacts.containsKey(c.key),
        )
        .toList();
    String query = '';
    final contact = await Navigator.of(context).push<ContactView>(
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, update) {
            final matches = available
                .where(
                  (c) =>
                      c.displayName.toLowerCase().contains(query) ||
                      c.publicKeyPrefix.contains(query),
                )
                .toList();
            return Scaffold(
              appBar: AppBar(
                title: AdaptiveTitle(strings.messageFiltersBlockContact),
              ),
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.lg),
                    child: TextField(
                      decoration: InputDecoration(
                        labelText: strings.contactsSearchHint,
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (s) =>
                          update(() => query = s.trim().toLowerCase()),
                    ),
                  ),
                  Expanded(
                    child: matches.isEmpty
                        ? Center(
                            child: Text(
                              strings.messageFiltersNoMatchingChatContacts,
                            ),
                          )
                        : ListView.builder(
                            itemCount: matches.length,
                            itemBuilder: (context, i) {
                              final c = matches[i];
                              return ListTile(
                                title: Text(c.displayName),
                                subtitle: Text(c.publicKeyPrefix),
                                trailing: const Icon(Icons.block),
                                onTap: () => Navigator.pop(context, c),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (contact != null && mounted)
      await _save(
        contacts: {...rules.contacts, contact.key: contact.displayName},
      );
  }

  Future<void> _resolve(HiddenMessage item, bool restore) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final resolved = await widget.store.resolveHidden(item, restore: restore);
      if (resolved && restore)
        widget.model.addMessage(item.thread, item.message, unread: true);
      if (mounted) setState(() => hidden.remove(item));
    } on Object {
      _error(strings.messageFiltersCouldNotUpdateHiddenMessages);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final rules = filters;
    return PopScope<void>(
      canPop: !review,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && review) setState(() => review = false);
      },
      child: Scaffold(
        appBar: AppBar(
          actions: const [ManualHelpButton(ManualTopic.filters)],
          leading: review
              ? BackButton(onPressed: () => setState(() => review = false))
              : null,
          title: AdaptiveTitle(
            review
                ? strings.messageFiltersHiddenMessages
                : strings.channelPreferencesMessageFilters,
          ),
        ),
        body: failed
            ? Center(
                child: TextButton(
                  onPressed: _load,
                  child: Text(strings.messageFiltersCouldNotLoadFiltersRetry),
                ),
              )
            : rules == null
            ? const Center(child: CircularProgressIndicator())
            : AbsorbPointer(
                absorbing: busy,
                child: review ? _review() : _rules(rules),
              ),
      ),
    );
  }

  Widget _rules(MessageFilters rules) => ListView(
    padding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.lg),
    children: [
      MeshCard(
        children: [
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined),
            title: Text(strings.messageFiltersHiddenMessages),
            subtitle: Text(strings.messageFiltersReviewUpTo200RecentMatches),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await _load();
              if (mounted) setState(() => review = true);
            },
          ),
        ],
      ),
      SectionHeader(strings.directMessagesSection),
      MeshCard(
        children: [
          ListTile(
            title: Text(strings.messageFiltersBlockContact),
            subtitle: Text(
              strings.messageFiltersHideFutureMessagesFromThisContact,
            ),
            trailing: const Icon(Icons.add),
            onTap: _contact,
          ),
          for (final e in rules.contacts.entries)
            ListTile(
              title: Text(e.value),
              subtitle: Text(e.key.substring('contact:'.length)),
              trailing: IconButton(
                tooltip: strings.messageFiltersUnblockContact,
                onPressed: () =>
                    _save(contacts: {...rules.contacts}..remove(e.key)),
                icon: const Icon(Icons.close),
              ),
            ),
        ],
      ),
      SectionHeader(strings.messageFiltersAllChannels),
      MeshCard(
        children: [
          ListTile(
            title: Text(strings.messageFiltersBlockChannelName),
            subtitle: Text(
              strings.messageFiltersMatchesAClaimedNameExactlyIgnoring,
            ),
            trailing: const Icon(Icons.add),
            onTap: () => _add(name: true),
          ),
          for (final name in rules.names)
            ListTile(
              title: Text(name),
              trailing: IconButton(
                tooltip: strings.messageFiltersUnblockName,
                onPressed: () => _save(names: {...rules.names}..remove(name)),
                icon: const Icon(Icons.close),
              ),
            ),
          ListTile(
            title: Text(strings.messageFiltersHidePhrase),
            subtitle: Text(
              strings.messageFiltersMatchesAnywhereInAMessageIgnoring,
            ),
            trailing: const Icon(Icons.add),
            onTap: () => _add(name: false),
          ),
          for (final text in rules.phrases)
            ListTile(
              title: Text(text),
              trailing: IconButton(
                tooltip: strings.messageFiltersRemovePhrase,
                onPressed: () =>
                    _save(phrases: {...rules.phrases}..remove(text)),
                icon: const Icon(Icons.close),
              ),
            ),
          SwitchListTile.adaptive(
            title: Text(strings.messageFiltersHideRepeats),
            subtitle: Text(strings.messageFiltersSameTextAndClaimedNameOn),
            value: rules.repeats,
            onChanged: (v) => _save(repeats: v),
          ),
        ],
      ),
    ],
  );

  Widget _review() => ListView.builder(
    padding: const EdgeInsets.symmetric(vertical: MeshbaseSpace.lg),
    itemCount: hidden.length + 1,
    itemBuilder: (context, i) {
      if (i == 0)
        return ListTile(
          title: Text(
            hidden.isEmpty
                ? strings.messageFiltersNoHiddenMessages
                : strings.messageFiltersRestoringAddsAMessageToChats,
          ),
        );
      final item = hidden[i - 1];
      final m = item.message;
      final title = [
        widget.model.displayTitleFor(item.thread),
        ?m.senderName,
      ].join(' / ');
      return MeshCard(
        children: [
          ListTile(
            title: Text(title),
            subtitle: Text(
              [
                _reasonLabel(item.reason),
                ?m.receivedAt?.toLocal().toString().split('.').first,
              ].join(' / '),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(MeshbaseSpace.lg),
            child: Text(m.text),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MeshbaseSpace.sm),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: MeshbaseSpace.sm,
              children: [
                TextButton(
                  onPressed: () => _resolve(item, false),
                  child: Text(strings.coverageDiscard),
                ),
                TextButton(
                  onPressed: () => _resolve(item, true),
                  child: Text(strings.directoryRestore),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
