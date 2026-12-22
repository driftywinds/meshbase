import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/error_text.dart';
import '../../core/heard_node.dart';
import '../../core/node_watchlist.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'contact_detail_page.dart';
import 'heard_detail_page.dart';
import 'watchlist_page.dart';

/// The local advert-observation history for the current radio: nodes whose
/// adverts the radio accepted, including unsaved snapshots. Saved rows open
/// their normal contact page; unsaved snapshots open a read-only snapshot page
/// with only the actions that are truthful without a radio contact.
class HeardPage extends StatelessWidget {
  const HeardPage({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final nodes = model.heardNodes;
        final radio = model.device?.publicKeyHex ?? '';
        return Scaffold(
          appBar: actionAppBar(
            context,
            title: strings.heardTitle,
            actions: <Widget>[
              const ManualHelpButton(ManualTopic.heard),
              if (controller?.store != null && NodeWatchlist.valid(radio))
                IconButton(
                  tooltip: strings.heardNodeWatchlist,
                  icon: const Icon(Icons.visibility_outlined),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => WatchlistPage(
                        model: model,
                        watchlist: controller!.store!.watchlist,
                        radio: radio,
                      ),
                    ),
                  ),
                ),
              if (nodes.isNotEmpty)
                IconButton(
                  key: const ValueKey<String>('heard-clear'),
                  tooltip: strings.heardClearAction,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: () => _confirmClear(context),
                ),
            ],
          ),
          body: nodes.isEmpty
              ? EmptyState(
                  icon: Icons.hearing_disabled,
                  title: strings.heardEmptyTitle,
                  body: strings.heardEmptyBody,
                )
              : Column(
                  children: <Widget>[
                    StatusBanner(
                      text:
                          '${strings.heardScopeCaveat}. ${strings.heardScopeNote}',
                      icon: Icons.info_outline,
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.only(top: 4, bottom: 24),
                        itemCount: nodes.length,
                        itemBuilder: (BuildContext context, int index) =>
                            _HeardRow(
                              node: nodes[index],
                              onTap: () => _open(context, nodes[index]),
                            ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Future<void> _open(BuildContext context, HeardNode node) async {
    final contact = model.contactByPublicKey(node.publicKeyHex);
    if (contact != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => ContactDetailPage(
            model: model,
            contactId: contact.id,
            controller: controller,
          ),
        ),
      );
      return;
    }
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => HeardDetailPage(
          model: model,
          publicKeyHex: node.publicKeyHex,
          controller: controller,
        ),
      ),
    );
    if (added == true && context.mounted) {
      _snack(context, strings.heardAdded);
    }
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(strings.heardClearConfirmTitle),
        content: Text(strings.heardClearConfirmBody),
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
            child: Text(strings.heardClearConfirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final radio = controller;
    try {
      if (radio != null) {
        await radio.clearHeardDevices();
      } else {
        model.clearHeardNodes();
      }
      if (context.mounted) _snack(context, strings.heardClearDone);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _HeardRow extends StatelessWidget {
  const _HeardRow({required this.node, required this.onTap});

  final HeardNode node;
  final VoidCallback onTap;

  IconData? get _typeIcon => switch (node.type) {
    ContactType.repeater => Icons.cell_tower,
    ContactType.roomServer => Icons.forum_outlined,
    ContactType.sensor => Icons.sensors,
    ContactType.chat || ContactType.unknown => null,
  };

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return ListTile(
      key: ValueKey<String>('heard-row-${node.publicKeyHex}'),
      leading: MeshAvatar(seed: node.displayName, icon: _typeIcon),
      title: Text(
        node.displayName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: 2),
          Text(
            '${node.typeLabel} · ${node.lastHeardAgeLabel} · '
            '${node.lastHeardSourceLabel}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: secondary,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: MeshbaseSpace.sm,
            runSpacing: MeshbaseSpace.xs,
            children: <Widget>[
              if (node.appObserved)
                MeshChip(
                  label: strings.heardAppObserved,
                  icon: Icons.hearing,
                  color: context.palette.onAccentContainer,
                  background: context.palette.accentContainer,
                ),
              if (node.radioRetained)
                MeshChip(
                  label: strings.heardRadioRetained,
                  icon: Icons.contacts_outlined,
                ),
              MeshChip(
                label: node.saved
                    ? strings.heardInContacts
                    : strings.heardNotInContacts,
                icon: node.saved ? Icons.check : Icons.person_add_alt,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            strings.heardRouteLocation(node.routeLabel, node.locationLabel),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: secondary,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
