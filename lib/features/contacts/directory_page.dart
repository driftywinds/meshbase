import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_alert_dialog.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/contact_directory.dart';
import '../../core/directory_actions.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'contact_detail_page.dart';

enum _Filter {
  all,
  onRadio,
  local,
  review;

  String get label => switch (this) {
    all => strings.directoryAll,
    onRadio => strings.directoryOnRadio,
    local => strings.directoryLocalOnly,
    review => strings.directoryReview,
  };
}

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
  _Filter filter = _Filter.all;
  String query = '';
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
        ? strings.directoryForget
        : restore
        ? strings.directoryRestore
        : strings.contactsArchive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.directoryConfirmAction(label, items.length)),
        scrollable: true,
        content: Text(
          [
            if (forget)
              strings.directoryDeleteThesePrivateNotesAndPhone
            else if (restore)
              strings.directoryAddToThisRadioWithPermissions
            else
              strings.directoryRemoveFromThisRadioAndKeep,
            '',
            for (final item in items)
              '${item.snapshot.displayName} · ${item.snapshot.publicKeyPrefix}',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings.cancelAction),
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
      feedback(strings.directoryComplete(label, completed));
    } on Object {
      feedback(
        strings.directoryStoppedAfterOfCheckThe(completed, items.length),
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
      builder: (context) => MeshAlertDialog(
        title: Text(c.displayName),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              dense: true,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(strings.publicKeyLabel),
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
              Text(
                strings.directoryPreviouslySavedAs(originally.snapshot.name),
              ),
            if (c.advertName.isNotEmpty && c.advertName != c.name)
              Text(strings.directoryAdvertName(c.advertName)),
            if (node != null)
              Text(
                strings.directoryFirstRecorded(
                  formatAge(
                    DateTime.fromMillisecondsSinceEpoch(
                      node.firstObservedAt * 1000,
                    ),
                  ),
                ),
              ),
            if (node != null && node.appObserved)
              Text(
                strings.directoryLastObserved(
                  formatAge(
                    DateTime.fromMillisecondsSinceEpoch(
                      node.lastObservedAt * 1000,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            TextFormField(
              textInputAction: TextInputAction.next,
              initialValue: labels,
              decoration: InputDecoration(
                labelText: strings.directoryGroups,
                hintText: strings.directoryFamilyFieldTeam,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                enabledBorder: const OutlineInputBorder(),
              ),
              onChanged: (v) => labels = v,
              maxLength: 160,
            ),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: note,
              decoration: InputDecoration(
                labelText: strings.directoryPrivateNotes,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                enabledBorder: const OutlineInputBorder(),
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
            child: Text(strings.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.directorySaveLocally),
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
      feedback(strings.directoryCouldnTSaveTheLocalEntry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(strings.directoryContactDirectory),
        actions: const [ManualHelpButton(ManualTopic.directory)],
      ),
      body: ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final device = model.device;
          if (device == null || device.publicKeyHex != owner)
            return EmptyState(
              icon: Icons.link_off,
              title: strings.directoryRadioChanged,
            );
          if (error)
            return EmptyState(
              icon: Icons.error_outline,
              title: strings.directoryCouldnTLoadDirectory,
              action: TextButton(
                onPressed: load,
                child: Text(strings.mapRetryAction),
              ),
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
          final eligible =
              model.connection == RadioConnection.connected && !busy;
          final stale = DateTime.now().subtract(const Duration(days: 90));
          final visible =
              entries.entries.where((pair) {
                final item = pair.value, c = item.snapshot;
                final live = current.containsKey(pair.key);
                final matches = switch (filter) {
                  _Filter.onRadio => live,
                  _Filter.local => !live,
                  _Filter.review =>
                    live &&
                        !c.favourite &&
                        c.lastAdvert != null &&
                        c.lastAdvert!.isBefore(stale),
                  _Filter.all => true,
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
                      strings.directoryRadioSlots(
                        current.length,
                        device.contactCap,
                      ),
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
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: strings.directoryNameGroupOrPublicKey,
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
                          for (final choice in _Filter.values)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                end: MeshbaseSpace.sm,
                              ),
                              child: ChoiceChip(
                                label: Text(choice.label),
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
                    if (filter == _Filter.review)
                      Text(
                        strings
                            .directoryNonFavouritesWithAnAdvertTimestampOlder,
                      ),
                    if (busy) const LinearProgressIndicator(),
                  ],
                ),
              ),
              Expanded(
                child: visible.isEmpty
                    ? EmptyState(
                        icon: Icons.contacts_outlined,
                        title: strings.mapSearchNoResults,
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
                                if (c.favourite) strings.favouriteLabel,
                                if (!live)
                                  item.archived
                                      ? strings.archivedChats
                                      : strings.directoryLocalOnly,
                                if (duplicates[c.displayName.toLowerCase()]! >
                                    1)
                                  strings.directorySharedName,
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
                                PopupMenuItem(
                                  value: 'notes',
                                  child: Text(strings.directoryNotesAndGroups),
                                ),
                                if (live)
                                  PopupMenuItem(
                                    value: 'details',
                                    child: Text(
                                      strings.directoryContactDetails,
                                    ),
                                  )
                                else
                                  PopupMenuItem(
                                    value: 'restore',
                                    enabled:
                                        eligible &&
                                        current.length < device.contactCap &&
                                        c.type != ContactType.unknown,
                                    child: Text(
                                      strings.directoryRestoreToRadio,
                                    ),
                                  ),
                                if (saved!.containsKey(key))
                                  PopupMenuItem(
                                    value: 'forget',
                                    child: Text(
                                      strings.directoryForgetLocalCopy,
                                    ),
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
                    label: Text(
                      strings.directoryArchiveSelected(selected.length),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
