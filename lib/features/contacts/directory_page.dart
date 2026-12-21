import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/contact_directory.dart';
import '../../core/directory_actions.dart';
import '../../core/radio/radio_controller.dart';
import 'contact_detail_page.dart';

class DirectoryPage extends StatefulWidget {
  const DirectoryPage({required this.radio, super.key});
  final RadioController radio;
  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  late final owner = widget.radio.model.device!.publicKeyHex;
  AppModel get model => widget.radio.model;
  ContactDirectory get db => widget.radio.store!.directory;
  Map<String, DirectoryEntry>? saved;
  final selected = <String>{};
  bool busy = false, error = false;
  String filter = 'All', query = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await db.load(owner);
      if (mounted)
        setState(() {
          saved = result;
          error = false;
        });
    } on Object {
      if (mounted) setState(() => error = true);
    }
  }

  void feedback(String message) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> perform(
    List<DirectoryEntry> items, {
    bool restore = false,
    bool forget = false,
  }) async {
    if (busy || items.isEmpty) return;
    final ops = DirectoryActions(widget.radio);
    final label = forget
        ? 'Forget'
        : restore
        ? 'Restore'
        : 'Archive';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '$label ${items.length} ${items.length == 1 ? 'contact' : 'contacts'}?',
        ),
        scrollable: true,
        content: Text(
          [
            if (forget)
              'Delete these private notes and phone snapshots. Chats and heard records stay on the phone.'
            else if (restore)
              'Add to this radio with permissions off and no saved route. Review permissions after restoring.'
            else
              'Remove from this radio and keep a local copy. Conversation history stays on the phone.',
            '',
            for (final item in items)
              '${item.snapshot.displayName} · ${item.snapshot.publicKeyPrefix}',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || owner != model.device?.publicKeyHex)
      return;
    setState(() => busy = true);
    var completed = 0;
    try {
      for (final item in items) {
        if (!mounted) break;
        if (forget) {
          await db.forget(owner, item.snapshot.publicKeyHex);
        } else if (restore) {
          await ops.restore(item);
        } else {
          await ops.archive(item);
        }
        completed++;
      }
      feedback('$label complete · $completed');
    } on Object {
      feedback(
        'Stopped after $completed of ${items.length}. Check the connection and radio contacts before trying again.',
      );
    } finally {
      await load();
      if (mounted)
        setState(() {
          busy = false;
          selected.clear();
        });
    }
  }

  Future<void> edit(DirectoryEntry item) async {
    final c = item.snapshot;
    final originally = saved![c.publicKeyHex.toLowerCase()];
    final node = model.heardNodeFor(c.publicKeyHex);
    var note = item.note, labels = item.labels;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        title: Text(c.displayName),
        contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              dense: true,
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text('Public key'),
              children: [
                SelectableText(
                  c.publicKeyHex,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontFamily: 'monospace'),
                ),
                const SizedBox(height: 12),
              ],
            ),
            if (originally != null && originally.snapshot.name != c.name)
              Text('Previously saved as ${originally.snapshot.name}'),
            if (c.advertName.isNotEmpty && c.advertName != c.name)
              Text('Advert name · ${c.advertName}'),
            if (node != null)
              Text(
                'First recorded ${formatAge(DateTime.fromMillisecondsSinceEpoch(node.firstObservedAt * 1000))}',
              ),
            if (node != null && node.appObserved)
              Text(
                'Last observed ${formatAge(DateTime.fromMillisecondsSinceEpoch(node.lastObservedAt * 1000))}',
              ),
            const SizedBox(height: 20),
            TextFormField(
              textInputAction: TextInputAction.next,
              initialValue: labels,
              decoration: const InputDecoration(
                labelText: 'Groups',
                hintText: 'Family, Field team',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                enabledBorder: OutlineInputBorder(),
              ),
              onChanged: (v) => labels = v,
              maxLength: 160,
            ),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: note,
              decoration: const InputDecoration(
                labelText: 'Private notes',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                enabledBorder: OutlineInputBorder(),
              ),
              maxLength: 2000,
              minLines: 2,
              maxLines: 5,
              onChanged: (v) => note = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save locally'),
          ),
        ],
      ),
    );
    if (!mounted || result != true || owner != model.device?.publicKeyHex)
      return;
    try {
      await db.save(
        owner,
        item.update(c, note: note.trim(), labels: labels.trim()),
      );
      await load();
    } on Object {
      feedback('Couldn’t save the local entry.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Contact directory')),
    body: ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final device = model.device;
        if (device == null || device.publicKeyHex != owner)
          return const EmptyState(icon: Icons.link_off, title: 'Radio changed');
        if (error)
          return EmptyState(
            icon: Icons.error_outline,
            title: 'Couldn’t load directory',
            action: TextButton(onPressed: load, child: const Text('Retry')),
          );
        if (saved == null)
          return const Center(child: CircularProgressIndicator());
        final entries = {...saved!};
        final current = {
          for (final c in model.contacts) c.publicKeyHex.toLowerCase(): c,
        };
        for (final pair in current.entries) {
          entries[pair.key] =
              entries[pair.key]?.update(pair.value, archived: false) ??
              DirectoryEntry(pair.value);
        }
        final duplicates = <String, int>{};
        for (final e in entries.values) {
          duplicates.update(
            e.snapshot.displayName.toLowerCase(),
            (n) => n + 1,
            ifAbsent: () => 1,
          );
        }
        final eligible = model.connection == RadioConnection.connected && !busy;
        final stale = DateTime.now().subtract(const Duration(days: 90));
        final visible =
            entries.entries.where((pair) {
              final item = pair.value, c = item.snapshot;
              final live = current.containsKey(pair.key);
              final matches = switch (filter) {
                'On radio' => live,
                'Local only' => !live,
                'Review' =>
                  live &&
                      !c.favourite &&
                      c.lastAdvert != null &&
                      c.lastAdvert!.isBefore(stale),
                _ => true,
              };
              return matches &&
                  [
                    c.name,
                    c.localName,
                    c.publicKeyHex,
                    item.labels,
                  ].any((s) => s.toLowerCase().contains(query));
            }).toList()..sort(
              (a, b) => a.value.snapshot.displayName.toLowerCase().compareTo(
                b.value.snapshot.displayName.toLowerCase(),
              ),
            );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MeshbaseSpace.gutter,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Radio slots · ${current.length} / ${device.contactCap}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: MeshbaseSpace.sm),
                  if (device.contactCap > 0)
                    LinearProgressIndicator(
                      value: (current.length / device.contactCap).clamp(
                        0.0,
                        1.0,
                      ),
                    ),
                  const SizedBox(height: MeshbaseSpace.md),
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Name, group or public key',
                    ),
                    onChanged: (v) => setState(() {
                      query = v.trim().toLowerCase();
                      selected.clear();
                    }),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final choice in [
                          'All',
                          'On radio',
                          'Local only',
                          'Review',
                        ])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: MeshbaseSpace.sm,
                            ),
                            child: ChoiceChip(
                              label: Text(choice),
                              selected: filter == choice,
                              onSelected: (_) => setState(() {
                                filter = choice;
                                selected.clear();
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (filter == 'Review')
                    const Text(
                      'Non-favourites with an advert timestamp older than 90 days. Check before archiving.',
                    ),
                  if (busy) const LinearProgressIndicator(),
                ],
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? const EmptyState(
                      icon: Icons.contacts_outlined,
                      title: 'No matching contacts',
                    )
                  : ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, i) {
                        final pair = visible[i],
                            key = pair.key,
                            item = pair.value,
                            c = item.snapshot;
                        final live = current.containsKey(key);
                        return ListTile(
                          leading: live
                              ? Checkbox(
                                  value: selected.contains(key),
                                  onChanged:
                                      !eligible ||
                                          c.favourite ||
                                          c.type == ContactType.unknown
                                      ? null
                                      : (v) => setState(() {
                                          if (v == true) {
                                            selected.add(key);
                                          } else {
                                            selected.remove(key);
                                          }
                                        }),
                                )
                              : const Icon(Icons.inventory_2_outlined),
                          title: Text(c.displayName),
                          subtitle: Text(
                            [
                              if (c.favourite) 'Favourite',
                              if (!live)
                                item.archived ? 'Archived' : 'Local only',
                              if (duplicates[c.displayName.toLowerCase()]! > 1)
                                'Shared name',
                              c.publicKeyPrefix,
                              ...item.groups,
                            ].join(' · '),
                          ),
                          onTap: busy ? null : () => edit(item),
                          trailing: PopupMenuButton<String>(
                            enabled: !busy,
                            onSelected: (action) {
                              switch (action) {
                                case 'details':
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => ContactDetailPage(
                                        model: model,
                                        contactId: c.id,
                                        controller: widget.radio,
                                      ),
                                    ),
                                  );
                                case 'restore':
                                  perform([item], restore: true);
                                case 'forget':
                                  perform([item], forget: true);
                                case 'notes':
                                  edit(item);
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'notes',
                                child: Text('Notes and groups'),
                              ),
                              if (live)
                                const PopupMenuItem(
                                  value: 'details',
                                  child: Text('Contact details'),
                                )
                              else
                                PopupMenuItem(
                                  value: 'restore',
                                  enabled:
                                      eligible &&
                                      current.length < device.contactCap &&
                                      c.type != ContactType.unknown,
                                  child: const Text('Restore to radio'),
                                ),
                              if (saved!.containsKey(key))
                                const PopupMenuItem(
                                  value: 'forget',
                                  child: Text('Forget local copy'),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            if (selected.isNotEmpty)
              SafeArea(
                top: false,
                child: FilledButton.icon(
                  onPressed: eligible
                      ? () => perform([
                          for (final p in visible)
                            if (selected.contains(p.key) &&
                                current.containsKey(p.key))
                              p.value,
                        ])
                      : null,
                  icon: const Icon(Icons.archive_outlined),
                  label: Text('Archive selected (${selected.length})'),
                ),
              ),
          ],
        );
      },
    ),
  );
}
