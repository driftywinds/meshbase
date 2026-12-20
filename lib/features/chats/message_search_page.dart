import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'thread_route.dart';

/// Substring search over the local history. The radio keeps no history, so
/// this is the only place old messages can be found once a thread is paged.
class MessageSearchPage extends StatefulWidget {
  const MessageSearchPage({
    required this.model,
    required this.controller,
    super.key,
  });

  final AppModel model;
  final RadioController controller;

  @override
  State<MessageSearchPage> createState() => _MessageSearchPageState();
}

class _MessageSearchPageState extends State<MessageSearchPage> {
  final TextEditingController _query = TextEditingController();
  List<({String threadKey, ChatMessageView message})> _results = const [];
  bool _searched = false;
  bool _more = false;
  bool _paging = false;

  Future<void> _loadMore() async {
    if (_paging || _loading || _results.isEmpty) return;
    final generation = _generation;
    final store = widget.controller.store;
    if (store == null) return;
    setState(() => _paging = true);
    try {
      final page = await store.searchMessages(
        _pendingQuery,
        beforeId: _results.last.message.id,
        limit: AppStore.searchPageSize + 1,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _more = page.length > AppStore.searchPageSize;
        _results = [..._results, ...page.take(AppStore.searchPageSize)];
      });
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(error))));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _paging = false);
    }
  }

  /// The trimmed query of the latest search, kept so the retry action of a
  /// failed search can run the same query again.
  String _pendingQuery = '';

  /// A store read that threw, shown as a [LoadFailure] instead of escaping the
  /// text field handler as an unhandled async error.
  Object? _error;
  bool _loading = false;
  int _generation = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final generation = ++_generation;
    _paging = false;
    final query = text.trim();
    _pendingQuery = query;
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _results = const [];
          _searched = false;
          _error = null;
          _loading = false;
        });
      }
      return;
    }
    final store = widget.controller.store;
    if (store == null) {
      // No store: the unavailable empty state covers this, nothing to read.
      if (mounted) {
        setState(() {
          _results = const [];
          _searched = false;
          _error = null;
          _loading = false;
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await store.searchMessages(
        query,
        limit: AppStore.searchPageSize + 1,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = results.take(AppStore.searchPageSize).toList();
        _more = results.length > AppStore.searchPageSize;
        _searched = true;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = const [];
        _searched = false;
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _retry() => _search(_pendingQuery);

  bool _opening = false;
  Future<void> _open(String threadKey, String messageId) async {
    final store = widget.controller.store;
    if (_opening || store == null) return;
    _opening = true;
    final generation = _generation;
    try {
      final messages = await store.messageContext(threadKey, messageId);
      if (!mounted ||
          generation != _generation ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      if (messages.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(Strings.missingSearchHit)));
        await _retry();
        return;
      }
      final index = messages.indexWhere((m) => m.id == messageId);
      final title = widget.model.displayTitleFor(threadKey);
      final channel = threadKey.startsWith('channel:');
      final center = ValueKey<String>('search-center-$messageId');
      Widget row(ChatMessageView message) {
        final selected = message.id == messageId;
        final sender = message.isOutbound
            ? Strings.you
            : message.senderName ?? title;
        return ListTile(
          key: ValueKey<String>('search-hit-${message.id}'),
          selected: selected,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
          title: Text(message.text),
          subtitle: Text('$sender · ${formatListTimestamp(message.time)}'),
        );
      }

      // Anchor the scroll viewport at the result even with variable row heights.
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (page) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: Column(
              children: [
                if (channel) const Text(Strings.channelWarning),
                Expanded(
                  child: CustomScrollView(
                    center: center,
                    anchor: 0.35,
                    slivers: [
                      SliverList.builder(
                        itemCount: index,
                        itemBuilder: (_, i) => row(messages[index - i - 1]),
                      ),
                      SliverList.builder(
                        key: center,
                        itemCount: messages.length - index,
                        itemBuilder: (_, i) => row(messages[index + i]),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: FilledButton(
                    onPressed: () => Navigator.of(page).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => ThreadRoute(
                          model: widget.model,
                          threadKey: threadKey,
                          controller: widget.controller,
                        ),
                      ),
                    ),
                    child: const Text(Strings.mapOpenChatAction),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } on Object catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(error))));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final storeMissing = widget.controller.store == null;
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.searchMessagesTitle)),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(MeshbaseSpace.md),
            child: TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _search,
              onSubmitted: _search,
              decoration: const InputDecoration(
                hintText: Strings.searchMessagesHint,
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: storeMissing
                ? const EmptyState(
                    icon: Icons.search_off,
                    title: Strings.searchUnavailableTitle,
                    body: Strings.searchUnavailableBody,
                  )
                : _loading
                ? const LoadingView()
                : error != null
                ? LoadFailure(error: describeError(error), onRetry: _retry)
                : _results.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: _searched
                        ? Strings.noMessagesMatch
                        : Strings.searchMessagesTitle,
                    body: _searched
                        ? Strings.noMessagesMatchBody
                        : Strings.searchMessagesHint,
                  )
                : ListView.builder(
                    itemCount: _results.length + (_more ? 1 : 0),
                    itemBuilder: (BuildContext context, int index) {
                      if (index == _results.length) {
                        return TextButton(
                          onPressed: _paging ? null : _loadMore,
                          child: _paging
                              ? const CircularProgressIndicator()
                              : const Text(Strings.loadOlderMessages),
                        );
                      }
                      final hit = _results[index];
                      final title = widget.model.displayTitleFor(hit.threadKey);
                      return ListTile(
                        leading: MeshAvatar(seed: title),
                        title: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          hit.message.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.palette.textSecondary,
                          ),
                        ),
                        trailing: Text(
                          formatListTimestamp(hit.message.time),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        onTap: () => _open(hit.threadKey, hit.message.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
