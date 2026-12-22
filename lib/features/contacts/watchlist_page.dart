import 'package:material_ui/material_ui.dart';

import '../../app/widgets/adaptive_title.dart';
import '../../core/app_model.dart';
import '../../core/node_watchlist.dart';
import '../../core/strings.dart';

class WatchlistPage extends StatefulWidget {
  const WatchlistPage({
    required this.model,
    required this.watchlist,
    required this.radio,
    super.key,
  });
  final String radio;
  final AppModel model;
  final NodeWatchlist watchlist;
  @override
  State<WatchlistPage> createState() => _WatchlistPageState();
}

class _WatchlistPageState extends State<WatchlistPage> {
  late final String _radio = widget.radio.toLowerCase();
  Map<String, bool>? _entries;
  bool _busy = false;
  String _query = '';

  bool _current = false;
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Alert taps can open another watchlist over this one. Refresh before
    // allowing edits again, even if an earlier read is still outstanding.
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_current) _load();
    _current = current;
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() => _busy = true);
    try {
      final entries = await widget.watchlist.list(_radio);
      if (mounted && generation == _generation)
        setState(() => _entries = entries);
    } on Object {
      if (mounted && generation == _generation) setState(() => _entries = null);
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _change(String key, bool? alerts) async {
    if (_busy || widget.model.device?.publicKeyHex.toLowerCase() != _radio)
      return;
    final generation = ++_generation;
    setState(() => _busy = true);
    try {
      await widget.watchlist.set(_radio, key, alerts: alerts);
      if (!mounted || generation != _generation) return;
      setState(() {
        if (alerts == null) {
          _entries!.remove(key);
        } else {
          _entries![key] = alerts;
        }
      });
    } on Object {
      if (mounted && generation == _generation)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.watchlistCouldNotSaveWatchlistChanges),
          ),
        );
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(title: AdaptiveTitle(strings.heardNodeWatchlist)),
      body: ListenableBuilder(
        listenable: widget.model,
        builder: (context, _) {
          final model = widget.model;
          if (model.device?.publicKeyHex.toLowerCase() != _radio)
            return Center(
              child: Text(strings.watchlistRadioChangedReopenTheWatchlist),
            );
          final entries = _entries;
          if (entries == null)
            return Center(
              child: _busy
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: _load,
                      child: Text(strings.watchlistCouldNotLoadWatchlistRetry),
                    ),
            );
          final heard = {
            for (final n in model.heardNodes)
              if (n.radioId.toLowerCase() == _radio)
                n.publicKeyHex.toLowerCase(): n,
          };
          final names = {
            for (final key in entries.keys) key: '',
            for (final n in heard.entries) n.key: n.value.name.trim(),
            for (final c in model.contacts)
              c.publicKeyHex.toLowerCase(): c.displayName,
          };
          final keys =
              names.keys
                  .where(
                    (key) =>
                        key != _radio &&
                        NodeWatchlist.valid(key) &&
                        (key.contains(_query) ||
                            names[key]!.toLowerCase().contains(_query)),
                  )
                  .toList()
                ..sort(
                  (a, b) => names[a]!.toLowerCase().compareTo(
                    names[b]!.toLowerCase(),
                  ),
                );
          final watching = keys.where(entries.containsKey).toList();
          final available = keys
              .where((key) => !entries.containsKey(key))
              .toList();
          final theme = Theme.of(context);
          final local = MaterialLocalizations.of(context);
          Widget heading(String text) => Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            child: Text(
              text,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          );
          Widget row(String key) {
            final alerts = entries[key];
            final node = heard[key];
            final at =
                node != null && node.appObserved && node.lastObservedAt > 0
                ? node.lastObservedTime
                : null;
            final name = names[key]!.isEmpty
                ? strings.watchlistUnnamedNode
                : names[key]!;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: theme.textTheme.titleMedium),
                          const SizedBox(height: 4),
                          InkWell(
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                scrollable: true,
                                title: Text(name),
                                content: SelectableText(key),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: Text(strings.closeAction),
                                  ),
                                ],
                              ),
                            ),
                            child: Text(
                              '${key.substring(0, 12)}…${key.substring(56)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            at == null
                                ? strings.watchlistNoAdvertRecordedByThisPhone
                                : strings.watchlistAdvertReceived(
                                    local.formatShortDate(at),
                                    local.formatTimeOfDay(
                                      TimeOfDay.fromDateTime(at),
                                      alwaysUse24HourFormat:
                                          MediaQuery.alwaysUse24HourFormatOf(
                                            context,
                                          ),
                                    ),
                                  ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (alerts != null)
                      IconButton(
                        tooltip: alerts
                            ? strings.watchlistDisableAdvertAlerts
                            : strings.watchlistEnableAdvertAlerts,
                        icon: Icon(
                          alerts
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_off_outlined,
                          color: alerts ? theme.colorScheme.primary : null,
                        ),
                        onPressed: _busy ? null : () => _change(key, !alerts),
                      ),
                    IconButton(
                      tooltip: alerts == null
                          ? strings.watchlistWatchNode
                          : strings.watchlistRemoveFromWatchlist,
                      icon: Icon(
                        alerts == null
                            ? Icons.add_circle_outline
                            : Icons.remove_circle_outline,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _change(key, alerts == null ? false : null),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Text(strings.watchlistSavedOnThisPhoneForThis),
              const SizedBox(height: 8),
              Text(
                strings.watchlistUseTheBellForAlertsQuiet,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: strings.watchlistSearchByNameOrPublicKey,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
              heading(strings.watchlistWatching(watching.length)),
              if (watching.isEmpty)
                Text(
                  _query.isNotEmpty
                      ? strings.watchlistNoMatchingWatchedNodes
                      : strings.watchlistAddASavedOrHeardNode,
                ),
              for (final key in watching)
                Builder(key: ValueKey(key), builder: (_) => row(key)),
              heading(strings.watchlistAvailable(available.length)),
              if (available.isEmpty)
                Text(strings.watchlistNoOtherSavedOrHeardNodes),
              for (final key in available)
                Builder(key: ValueKey(key), builder: (_) => row(key)),
            ],
          );
        },
      ),
    );
  }
}
