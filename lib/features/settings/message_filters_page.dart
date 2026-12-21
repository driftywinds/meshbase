import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/message_filters.dart';
import 'input_dialog.dart';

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
      _error('Could not save filters.');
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
      title: name ? 'Block channel name' : 'Hide phrase',
      hint: name ? 'Claimed sender name' : 'Text to match',
      autocorrect: false,
      validator: (s) => s.trim().isEmpty || s.trim().length > 80
          ? 'Enter 1 to 80 characters'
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
              appBar: AppBar(title: const Text('Block contact')),
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(MeshbaseSpace.lg),
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Search contacts',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (s) =>
                          update(() => query = s.trim().toLowerCase()),
                    ),
                  ),
                  Expanded(
                    child: matches.isEmpty
                        ? const Center(child: Text('No matching chat contacts'))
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
      _error('Could not update hidden messages.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = filters;
    return PopScope<void>(
      canPop: !review,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && review) setState(() => review = false);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: review
              ? BackButton(onPressed: () => setState(() => review = false))
              : null,
          title: Text(review ? 'Hidden messages' : 'Message filters'),
        ),
        body: failed
            ? Center(
                child: TextButton(
                  onPressed: _load,
                  child: const Text('Could not load filters. Retry'),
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
            title: const Text('Hidden messages'),
            subtitle: const Text(
              'Review up to 200 recent matches. Older matches are discarded.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await _load();
              if (mounted) setState(() => review = true);
            },
          ),
        ],
      ),
      const SectionHeader('Direct messages'),
      MeshCard(
        children: [
          ListTile(
            title: const Text('Block contact'),
            subtitle: const Text(
              'Hide future messages from this contact on this phone.',
            ),
            trailing: const Icon(Icons.add),
            onTap: _contact,
          ),
          for (final e in rules.contacts.entries)
            ListTile(
              title: Text(e.value),
              subtitle: Text(e.key.substring('contact:'.length)),
              trailing: IconButton(
                tooltip: 'Unblock contact',
                onPressed: () =>
                    _save(contacts: {...rules.contacts}..remove(e.key)),
                icon: const Icon(Icons.close),
              ),
            ),
        ],
      ),
      const SectionHeader('All channels'),
      MeshCard(
        children: [
          ListTile(
            title: const Text('Block channel name'),
            subtitle: const Text(
              'Matches a claimed name exactly, ignoring case. Names can be spoofed.',
            ),
            trailing: const Icon(Icons.add),
            onTap: () => _add(name: true),
          ),
          for (final name in rules.names)
            ListTile(
              title: Text(name),
              trailing: IconButton(
                tooltip: 'Unblock name',
                onPressed: () => _save(names: {...rules.names}..remove(name)),
                icon: const Icon(Icons.close),
              ),
            ),
          ListTile(
            title: const Text('Hide phrase'),
            subtitle: const Text(
              'Matches anywhere in a message, ignoring case.',
            ),
            trailing: const Icon(Icons.add),
            onTap: () => _add(name: false),
          ),
          for (final text in rules.phrases)
            ListTile(
              title: Text(text),
              trailing: IconButton(
                tooltip: 'Remove phrase',
                onPressed: () =>
                    _save(phrases: {...rules.phrases}..remove(text)),
                icon: const Icon(Icons.close),
              ),
            ),
          SwitchListTile.adaptive(
            title: const Text('Hide repeats'),
            subtitle: const Text(
              'Same text and claimed name on the same channel within a minute. May hide genuine repeats.',
            ),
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
                ? 'No hidden messages'
                : 'Restoring adds a message to Chats without a notification.',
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
                item.reason,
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
                  child: const Text('Discard'),
                ),
                TextButton(
                  onPressed: () => _resolve(item, true),
                  child: const Text('Restore'),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
