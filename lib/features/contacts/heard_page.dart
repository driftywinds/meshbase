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
        final actions = <Widget>[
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
        ];
        return Scaffold(
          // The three actions share the title row when AdaptiveTitle can show
          // the whole title beside them at the current text scale; otherwise
          // the shared bar stacks the actions on their own row.
          appBar:
              _titleFitsBesideActions(
                context,
                strings.heardTitle,
                actions.length,
              )
              ? AppBar(
                  title: AdaptiveTitle(strings.heardTitle),
                  actions: actions,
                )
              : actionAppBar(
                  context,
                  title: strings.heardTitle,
                  actions: actions,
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
                      text: strings.heardScopeNote,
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
    // One metadata line. appObserved already determines the phone-observation
    // clock ("Observed by this phone"), so it is stated once as "Heard live";
    // radioRetained (details source) and saved (radio contact membership) are
    // separate facts and stay.
    final facts = <String>[
      node.typeLabel,
      node.lastHeardAgeLabel,
      if (node.appObserved)
        strings.heardAppObserved
      else
        node.lastHeardSourceLabel,
      if (node.radioRetained) strings.heardRadioRetained,
      node.saved ? strings.heardInContacts : strings.heardNotInContacts,
    ];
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
          Text(facts.join(' · '), softWrap: true, style: secondary),
          const SizedBox(height: 6),
          Text(
            strings.heardRouteLocation(node.routeLabel, node.locationLabel),
            style: secondary,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Whether [AdaptiveTitle] can show [label] beside [actionCount] 48 dp actions
/// in the title row without falling back to its horizontal scroller.
///
/// Mirrors AdaptiveTitle's fit checks with the width AppBar leaves for the
/// title and AppBar's clamped title text scaling. When this is false the page
/// uses [actionAppBar], which moves the actions to their own row.
bool _titleFitsBesideActions(
  BuildContext context,
  String label,
  int actionCount,
) {
  final width =
      MediaQuery.sizeOf(context).width -
      MediaQuery.paddingOf(context).horizontal;
  final leading = (Navigator.maybeOf(context)?.canPop() ?? false)
      ? kToolbarHeight
      : 0.0;
  final trailing = actionCount * kMinInteractiveDimension;
  final available =
      width - leading - trailing - NavigationToolbar.kMiddleSpacing * 2;
  if (available <= 0) return false;
  final theme = Theme.of(context);
  final base =
      theme.appBarTheme.titleTextStyle ??
      theme.textTheme.titleLarge ??
      const TextStyle();
  final overrides = TextStyle(
    fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
    height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
    letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
    wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
  );
  // AppBar clamps the title's text scale to the same value.
  final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.34);
  bool fits(TextStyle candidate, int lines) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: candidate.merge(overrides)),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.maybeLocaleOf(context),
      maxLines: lines,
    )..layout(maxWidth: available);
    final ok =
        !painter.didExceedMaxLines &&
        painter.height <= 52 &&
        painter.computeLineMetrics().every((line) => line.width <= available);
    painter.dispose();
    return ok;
  }

  final size = base.fontSize ?? 21;
  final compact = base.copyWith(fontSize: size > 18 ? 18 : size, height: 1.15);
  if (fits(base, 1)) return true;
  if (fits(compact, 1)) return true;
  if (fits(compact, 2)) return true;
  if (size > 16) {
    final wrapped = base.copyWith(fontSize: 16, height: 1.15);
    if (fits(wrapped, 2)) return true;
  }
  return false;
}
