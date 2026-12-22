import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/main_tab_toolbar.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/meshbase_popup_menu_button.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../chats/thread_route.dart';
import '../settings/input_dialog.dart';
import 'contact_detail_page.dart';
import 'contact_edit_page.dart';
import 'contact_qr_page.dart';
import 'contact_sort.dart';
import 'directory_page.dart';
import 'heard_page.dart';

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
  final _search = TextEditingController();
  ContactSort _sort = const ContactSort();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadSort());
  }

  Future<void> _loadSort() async {
    final raw = await widget.controller?.loadContactsSort();
    if (!mounted) return;
    final parsed = ContactSort.tryParse(raw);
    if (parsed != null) setState(() => _sort = parsed);
  }

  void _setSort(ContactSort next) {
    setState(() => _sort = next);
    unawaited(widget.controller?.saveContactsSort(next.encode()));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final actionStyle = TextButton.styleFrom(
      padding: EdgeInsets.zero,
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 13),
      minimumSize: const Size(48, 48),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.model,
        widget.controller?.store?.library,
      ]),
      builder: (BuildContext context, Widget? _) {
        final all = widget.model.contacts;
        final query = _search.text.trim().toLowerCase();
        final filtered = query.isEmpty
            ? all
            : all
                  .where(
                    (ContactView c) =>
                        c.displayName.toLowerCase().contains(query) ||
                        c.name.toLowerCase().contains(query) ||
                        c.publicKeyPrefix.toLowerCase().contains(query),
                  )
                  .toList();
        final contacts = sortContacts(filtered, _sort);

        return Scaffold(
          appBar: AppBar(
            title: AdaptiveTitle(strings.tabContacts),
            actions: <Widget>[
              MainTabToolbar(
                manualTopic: ManualTopic.add,
                model: widget.model,
                controller: widget.controller,
              ),
            ],
          ),
          floatingActionButton: widget.controller == null
              ? null
              : FloatingActionButton(
                  tooltip: strings.addContactAction,
                  onPressed: _showAddSheet,
                  child: const Icon(Icons.person_add),
                ),
          body: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.sm,
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.xs,
                ),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: strings.contactsSearchHint,
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: strings.clearContactSearch,
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(_search.clear),
                          ),
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(MeshbaseRadius.pill),
                      ),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(MeshbaseRadius.pill),
                      ),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: const BorderRadius.all(
                        Radius.circular(MeshbaseRadius.pill),
                      ),
                      borderSide: BorderSide(
                        color: context.palette.accent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.xs,
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.sm,
                ),
                // Two deliberate rows: the labelled actions centred
                // together, then the count pinned left with the sort field
                // and direction toggle pinned right. The sort row is a Row:
                // the count takes the spare width and ellipsizes, so the two
                // right-hand controls never move or lose their 48dp targets at
                // narrow widths or large text scales.
                child: Column(
                  key: const ValueKey<String>('contacts-header'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _ContactActions(
                      key: const ValueKey<String>('contacts-header-actions'),
                      children: <Widget>[
                        if (widget.controller?.store != null &&
                            widget.model.device != null)
                          TextButton.icon(
                            style: actionStyle,
                            key: const ValueKey<String>('contacts-archive'),
                            label: Text(strings.contactsArchive),
                            icon: const Icon(
                              Icons.inventory_2_outlined,
                              size: 18,
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    DirectoryPage(radio: widget.controller!),
                              ),
                            ),
                          ),
                        TextButton.icon(
                          style: actionStyle,
                          key: const ValueKey<String>('contacts-heard'),
                          onPressed: _openHeard,
                          icon: const Icon(Icons.hearing, size: 18),
                          label: Text(strings.heardAction),
                        ),
                        TextButton.icon(
                          style: actionStyle,
                          key: const ValueKey<String>('contacts-share-me'),
                          onPressed:
                              widget.controller == null ||
                                  widget.model.device == null
                              ? null
                              : () => _openQr(1),
                          icon: const Icon(Icons.qr_code_2, size: 18),
                          label: Text(strings.shareMeAction),
                        ),
                      ],
                    ),
                    Row(
                      key: const ValueKey<String>('contacts-header-sort'),
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            strings.contactCount(contacts.length),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: context.palette.textSecondary,
                                ),
                          ),
                        ),
                        const SizedBox(width: MeshbaseSpace.xs),
                        Row(
                          key: const ValueKey<String>(
                            'contacts-header-sort-controls',
                          ),
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            MeshbasePopupMenuButton<ContactSortField>(
                              key: const ValueKey<String>('contacts-sort-menu'),
                              tooltip: strings.contactSortTooltip,
                              icon: Icon(
                                Icons.sort,
                                size: 24,
                                color: context.palette.textSecondary,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: MeshbaseTarget.minSize,
                                minHeight: MeshbaseTarget.minSize,
                              ),
                              initialValue: _sort.field,
                              onSelected: (ContactSortField field) => _setSort(
                                ContactSort(
                                  field: field,
                                  ascending: field == ContactSortField.name,
                                ),
                              ),
                              itemBuilder: (BuildContext context) =>
                                  <PopupMenuEntry<ContactSortField>>[
                                    PopupMenuItem<ContactSortField>(
                                      value: ContactSortField.lastHeard,
                                      child: Text(strings.contactSortLastHeard),
                                    ),
                                    PopupMenuItem<ContactSortField>(
                                      value: ContactSortField.name,
                                      child: Text(strings.contactSortName),
                                    ),
                                    PopupMenuItem<ContactSortField>(
                                      value: ContactSortField.lastModified,
                                      child: Text(
                                        strings.contactSortLastModified,
                                      ),
                                    ),
                                  ],
                            ),
                            // Small gap between the two right-hand buttons; the
                            // direction glyph is 20dp inside the default 48dp
                            // IconButton target.
                            const SizedBox(width: MeshbaseSpace.xs),
                            IconButton(
                              key: const ValueKey<String>(
                                'contacts-sort-direction',
                              ),
                              tooltip: _sort.ascending
                                  ? strings.contactSortDescending
                                  : strings.contactSortAscending,
                              icon: Icon(
                                _sort.ascending
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward,
                                size: 20,
                                color: context.palette.textSecondary,
                              ),
                              onPressed: () => _setSort(
                                ContactSort(
                                  field: _sort.field,
                                  ascending: !_sort.ascending,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: contacts.isEmpty
                    ? (all.isEmpty
                          ? EmptyState(
                              icon: Icons.badge_outlined,
                              title: strings.contactsEmptyTitle,
                              body: strings.contactsEmptyBody,
                            )
                          : EmptyState(
                              icon: Icons.search_off,
                              title: strings.noContactsMatch,
                            ))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: contacts.length,
                        itemBuilder: (BuildContext context, int index) =>
                            _ContactRow(
                              contact: contacts[index],
                              toneIndex: widget.controller?.store?.library.tone(
                                'contact:${contacts[index].id}',
                              ),
                              onTap: () => _openDetail(contacts[index]),
                              onMessage:
                                  contacts[index].type == ContactType.chat
                                  ? () => _openChat(contacts[index])
                                  : null,
                              onMessageUnavailable:
                                  contacts[index].type == ContactType.chat
                                  ? null
                                  : () => _snack(strings.messageUnavailable),
                              lastSnr: widget.model.latestReceivedSnrFor(
                                contacts[index].key,
                              ),
                              onResetPath: widget.controller == null
                                  ? null
                                  : () => _resetPath(contacts[index]),
                              onToggleFavourite: () =>
                                  _toggleFavourite(contacts[index]),
                            ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openHeard() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            HeardPage(model: widget.model, controller: widget.controller),
      ),
    );
  }

  void _openDetail(ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactDetailPage(
          model: widget.model,
          contactId: contact.id,
          controller: widget.controller,
        ),
      ),
    );
  }

  void _openChat(ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ThreadRoute(
          model: widget.model,
          threadKey: contact.key,
          controller: widget.controller,
        ),
      ),
    );
  }

  Future<void> _resetPath(ContactView contact) async {
    final controller = widget.controller;
    if (controller == null) return;
    if (widget.model.connection != RadioConnection.connected) {
      _snack(strings.noRadioForTools);
      return;
    }
    try {
      await controller.resetContactPath(bytesFromHex(contact.publicKeyHex));
      _snack(strings.commandSent);
    } on Object catch (error) {
      _snack(describeError(error));
    }
  }

  Future<void> _toggleFavourite(ContactView contact) async {
    final controller = widget.controller;
    if (controller == null ||
        widget.model.connection != RadioConnection.connected) {
      _snack(strings.noRadioForTools);
      return;
    }
    try {
      final favourite = await controller.toggleFavourite(contact);
      _snack(favourite ? strings.favouriteAdded : strings.favouriteRemoved);
    } on Object catch (error) {
      _snack(describeError(error));
    }
  }

  Future<void> _showAddSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.qr_code_scanner),
              title: Text(strings.scanContactQr),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openQr(0);
              },
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_2),
              title: Text(strings.showMyContactQr),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openQr(1);
              },
            ),
            ListTile(
              leading: const Icon(Icons.key),
              title: Text(strings.addContactAction),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _addByKey();
              },
            ),
            ListTile(
              leading: const Icon(Icons.download),
              title: Text(strings.importContactAction),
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

  Future<void> _openQr(int initialTab) async {
    final controller = widget.controller;
    if (controller == null) return;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (BuildContext context) => ContactQrPage(
          model: widget.model,
          controller: controller,
          initialTab: initialTab,
        ),
      ),
    );
    if (result != null && mounted) _snack(result);
  }

  Future<void> _addByKey() async {
    final controller = widget.controller;
    if (controller == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            ContactEditPage(controller: controller),
      ),
    );
    if (saved == true && mounted) _snack(strings.changeApplied);
  }

  Future<void> _importPacket() async {
    final controller = widget.controller;
    if (controller == null) return;
    final text = await promptText(
      context,
      title: strings.importContactTitle,
      hint: strings.packetHexHint,
    );
    if (text == null || !mounted) return;
    final bytes = parseAnyHexBytes(text);
    if (bytes == null || bytes.length < 98) {
      _snack(strings.invalidValue);
      return;
    }
    try {
      await controller.importContact(bytes);
      _snack(strings.importSent);
    } on Object catch (error) {
      _snack(describeError(error));
    }
  }
}

enum _RowAction { info, message, resetPath, favourite }

class _ContactRow extends StatelessWidget {
  final int? toneIndex;
  const _ContactRow({
    this.toneIndex,
    required this.contact,
    required this.onTap,
    this.onMessage,
    this.onMessageUnavailable,
    this.lastSnr,
    this.onResetPath,
    required this.onToggleFavourite,
  });

  final ContactView contact;
  final VoidCallback onTap;
  final VoidCallback? onMessage;
  final VoidCallback? onMessageUnavailable;
  final double? lastSnr;
  final VoidCallback? onResetPath;
  final VoidCallback onToggleFavourite;

  /// Infrastructure nodes get a glyph; people get their initial.
  IconData? get _typeIcon => switch (contact.type) {
    ContactType.repeater => Icons.cell_tower,
    ContactType.roomServer => Icons.forum_outlined,
    ContactType.sensor => Icons.sensors,
    ContactType.chat || ContactType.unknown => null,
  };

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final palette = context.palette;
    final advert = contact.lastAdvert;
    // Like the sort order, a null or zero advert timestamp is unknown; never
    // render the epoch as a heard age.
    final heard = advert != null && advert.millisecondsSinceEpoch > 0
        ? advert
        : null;
    final hasPlace = contact.latE6 != null && contact.lonE6 != null;
    final canMessage = onMessage != null;
    final statusParts = <String>[
      contact.routeLabel,
      if (heard != null) strings.contactsHeard(formatShortAge(heard)),
      if (lastSnr != null) strings.lastMsgSnr(lastSnr!),
    ];
    final favouriteLabel = contact.favourite
        ? strings.removeFavouriteAction
        : strings.addFavouriteAction;
    return _SwipeActionRow(
      dismissKey: ValueKey<String>('contact-swipe-${contact.id}'),
      // A swipe is an action, never a removal: returning false brings the
      // row back after the same message/favourite handlers the overflow uses.
      onSwipe: (DismissDirection direction) {
        if (direction == DismissDirection.startToEnd) {
          if (onMessage != null) {
            onMessage!();
          } else {
            onMessageUnavailable?.call();
          }
        } else if (direction == DismissDirection.endToStart) {
          onToggleFavourite();
        }
      },
      background: _SwipeActionBackground(
        alignment: Alignment.centerLeft,
        icon: Icons.chat_bubble_outline,
        label: canMessage ? strings.messageAction : strings.messageUnavailable,
        backgroundColor: canMessage
            ? palette.accentContainer
            : palette.surfaceRaised,
        foregroundColor: canMessage
            ? palette.onAccentContainer
            : palette.textSecondary,
      ),
      secondaryBackground: _SwipeActionBackground(
        alignment: Alignment.centerRight,
        icon: contact.favourite ? Icons.star : Icons.star_border,
        label: favouriteLabel,
        backgroundColor: palette.accentContainer,
        foregroundColor: palette.onAccentContainer,
      ),
      child: ListTile(
        leading: MeshAvatar(
          seed: contact.displayName,
          icon: _typeIcon,
          toneIndex: toneIndex,
        ),
        title: Text(
          contact.displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _ContactStatusLine(
              key: ValueKey<String>('contact-status-${contact.id}'),
              parts: statusParts,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
            ),
            if (contact.type == ContactType.repeater ||
                contact.type == ContactType.roomServer ||
                contact.type == ContactType.sensor ||
                hasPlace ||
                contact.favourite)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: MeshbaseSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (contact.type == ContactType.repeater ||
                        contact.type == ContactType.roomServer ||
                        contact.type == ContactType.sensor)
                      MeshChip(label: contact.typeLabel),
                    if (hasPlace)
                      Icon(
                        Icons.place_outlined,
                        size: 16,
                        color: palette.textSecondary,
                      ),
                    if (contact.favourite)
                      Icon(Icons.star, size: 16, color: palette.accent),
                  ],
                ),
              ),
          ],
        ),
        trailing: MeshbasePopupMenuButton<_RowAction>(
          tooltip: strings.moreTooltip,
          padding: EdgeInsets.zero,
          icon: Icon(Icons.more_vert, size: 20, color: palette.textSecondary),
          onSelected: (_RowAction action) {
            switch (action) {
              case _RowAction.info:
                onTap();
              case _RowAction.message:
                onMessage?.call();
              case _RowAction.resetPath:
                onResetPath?.call();
              case _RowAction.favourite:
                onToggleFavourite();
            }
          },
          itemBuilder: (BuildContext context) => <PopupMenuEntry<_RowAction>>[
            PopupMenuItem<_RowAction>(
              value: _RowAction.info,
              child: _RowMenuItem(
                icon: Icons.info_outline,
                label: strings.contactInfoAction,
              ),
            ),
            PopupMenuItem<_RowAction>(
              value: _RowAction.favourite,
              child: _RowMenuItem(
                icon: contact.favourite ? Icons.star : Icons.star_border,
                label: favouriteLabel,
              ),
            ),
            if (onMessage != null)
              PopupMenuItem<_RowAction>(
                value: _RowAction.message,
                child: _RowMenuItem(
                  icon: Icons.chat_bubble_outline,
                  label: strings.messageAction,
                ),
              ),
            if (onResetPath != null)
              PopupMenuItem<_RowAction>(
                value: _RowAction.resetPath,
                child: _RowMenuItem(
                  icon: Icons.link_off,
                  label: strings.resetPathAction,
                ),
              ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

/// The compact status as separately wrapping fragments. A single ellipsized
/// line drops the SNR at phone widths and large text scales; each fragment is
/// laid out with the available width, so the full SNR always remains visible.
class _ContactStatusLine extends StatelessWidget {
  const _ContactStatusLine({
    super.key,
    required this.parts,
    required this.style,
  });

  final List<String> parts;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final label = parts.join(' · ');
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Wrap(
        spacing: MeshbaseSpace.xs,
        runSpacing: 0,
        children: <Widget>[
          for (var i = 0; i < parts.length; i++)
            Text(
              i == parts.length - 1 ? parts[i] : '${parts[i]} ·',
              softWrap: true,
              style: style,
            ),
        ],
      ),
    );
  }
}

class _SwipeActionRow extends StatefulWidget {
  const _SwipeActionRow({
    required this.dismissKey,
    required this.onSwipe,
    required this.background,
    required this.secondaryBackground,
    required this.child,
  });

  final Key dismissKey;
  final void Function(DismissDirection direction) onSwipe;
  final Widget background;
  final Widget secondaryBackground;
  final Widget child;

  @override
  State<_SwipeActionRow> createState() => _SwipeActionRowState();
}

class _SwipeActionRowState extends State<_SwipeActionRow> {
  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: widget.dismissKey,
      direction: DismissDirection.horizontal,
      dismissThresholds: const <DismissDirection, double>{
        DismissDirection.startToEnd: 0.3,
        DismissDirection.endToStart: 0.3,
      },
      confirmDismiss: (DismissDirection direction) {
        widget.onSwipe(direction);
        return Future<bool>.value(false);
      },
      // Dismissible only rebuilds its background when the parent does. Rebuild
      // on each movement so the background is removed once the row is back.
      onUpdate: (_) => setState(() {}),
      background: widget.background,
      secondaryBackground: widget.secondaryBackground,
      child: widget.child,
    );
  }
}

class _SwipeActionBackground extends StatelessWidget {
  const _SwipeActionBackground({
    required this.alignment,
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final Alignment alignment;
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: backgroundColor,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: MeshbaseSpace.xl),
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          label: label,
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: foregroundColor),
              const SizedBox(width: MeshbaseSpace.sm),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: foregroundColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowMenuItem extends StatelessWidget {
  const _RowMenuItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: context.palette.textSecondary),
        const SizedBox(width: MeshbaseSpace.md),
        Expanded(child: Text(label)),
      ],
    );
  }
}

class _ContactActions extends StatelessWidget {
  const _ContactActions({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    if (children.length == 3 &&
        MediaQuery.textScalerOf(context).scale(13) <= 16) {
      return Row(
        children: [for (final button in children) Expanded(child: button)],
      );
    }
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: MeshbaseSpace.sm,
      runSpacing: MeshbaseSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}
