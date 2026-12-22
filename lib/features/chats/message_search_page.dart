import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/app_store.dart';
import '../../core/chat_message.dart';
import '../../core/error_text.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'saved_messages.dart';
import 'thread_route.dart';

/// Substring search over the local history. The radio keeps no history, so
/// this is the only place old messages can be found once a thread is paged.
class MessageSearchPage extends StatefulWidget {
  const MessageSearchPage({
    required this.model,
    required this.controller,
    this.thread,
    super.key,
  });

  final String? thread;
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
  bool _starred = false;
  String? _sender;
  DateTime? _day;
  bool get _filtered =>
      _starred || widget.thread != null || _day != null || _sender != null;

  @override
  void initState() {
    super.initState();
    if (widget.thread != null) unawaited(_search(''));
  }

  Future<void> _pickDay() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: _day ?? DateTime.now(),
      firstDate: DateTime(1970),
      lastDate: DateTime(2106),
    );
    if (!mounted || chosen == null) return;
    setState(() => _day = chosen);
    await _search(_query.text);
  }

  Future<void> _pickSender() async {
    var sender = _sender ?? '';
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(strings.searchChannelSender),
        content: TextFormField(
          autofocus: true,
          initialValue: sender,
          decoration: InputDecoration(helperText: strings.channelWarning),
          onChanged: (value) => sender = value,
          onFieldSubmitted: (value) => Navigator.pop(dialog, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(strings.closeAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, sender.trim()),
            child: Text(strings.applySender),
          ),
        ],
      ),
    );
    if (!mounted || chosen == null) return;
    setState(() => _sender = chosen.isEmpty ? null : chosen);
    await _search(_query.text);
  }

  Future<List<({String threadKey, ChatMessageView message})>> _read(
    AppStore store,
    String text, {
    String? beforeId,
    required int limit,
  }) => _filtered
      ? store.filteredMessages(
          text,
          beforeId: beforeId,
          limit: limit,
          starred: _starred,
          day: _day,
          thread: widget.thread,
          sender: _sender,
        )
      : store.searchMessages(text, beforeId: beforeId, limit: limit);

  Future<void> _loadMore() async {
    if (_paging || _loading || _results.isEmpty) return;
    final generation = _generation;
    final store = widget.controller.store;
    if (store == null) return;
    setState(() => _paging = true);
    try {
      final page = await _read(
        store,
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
  Timer? _debounce;

  void _schedule(String text) {
    final query = text.trim();
    if (query == _pendingQuery) return;
    _debounce?.cancel();
    if (query.isEmpty) {
      unawaited(_search(query));
      return;
    }
    // Invalidate outstanding reads immediately, before waiting for a pause.
    _generation++;
    _pendingQuery = query;
    setState(() {
      _error = null;
      _paging = false;
      _loading = true;
    });
    _debounce = Timer(
      const Duration(milliseconds: 200),
      () => unawaited(_search(query)),
    );
  }

  void _submit(String text) {
    if (_debounce?.isActive == true ||
        text.trim() != _pendingQuery ||
        _error != null) {
      unawaited(_search(text));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    _debounce?.cancel();
    final generation = ++_generation;
    _paging = false;
    final query = text.trim();
    _pendingQuery = query;
    if (query.isEmpty && !_filtered) {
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
      final results = await _read(
        store,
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

  TextSpan _excerpt(String text) {
    final match = RegExp(
      RegExp.escape(_pendingQuery),
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return TextSpan(text: text);
    final prefix = text.substring(0, match.start);
    // Keep the match in view and avoid splitting grapheme clusters.
    final leading = prefix.characters;
    return TextSpan(
      children: [
        TextSpan(
          text: leading.length > 14
              ? '…${leading.skip(leading.length - 14)}'
              : prefix,
        ),
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: context.palette.textPrimary,
          ),
        ),
        TextSpan(text: text.substring(match.end)),
      ],
    );
  }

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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.missingSearchHit)));
        await _retry();
        return;
      }
      final index = messages.indexWhere((m) => m.id == messageId);
      final title = widget.model.displayTitleFor(threadKey);
      final channel = threadKey.startsWith('channel:');
      final center = ValueKey<String>('search-center-$messageId');
      Widget row(BuildContext page, ChatMessageView message) {
        final selected = message.id == messageId;
        final sender = message.isOutbound
            ? strings.you
            : message.senderName ?? title;
        final palette = page.palette;
        final type = Theme.of(page).textTheme;
        final foreground = selected
            ? palette.onAccentContainer
            : palette.textPrimary;
        return Semantics(
          selected: selected,
          container: true,
          child: Container(
            key: ValueKey<String>('search-hit-${message.id}'),
            margin: const EdgeInsets.symmetric(
              horizontal: MeshbaseSpace.gutter,
              vertical: MeshbaseSpace.xs,
            ),
            padding: const EdgeInsets.all(MeshbaseSpace.md),
            decoration: BoxDecoration(
              color: selected ? palette.accentContainer : palette.surface,
              borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
              border: selected ? Border.all(color: palette.accent) : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: MeshbaseSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (selected)
                      Icon(
                        Icons.search,
                        size: MeshbaseSpace.lg,
                        color: foreground,
                        semanticLabel: strings.searchMatch,
                      ),
                    Text(
                      sender,
                      style: type.labelLarge?.copyWith(color: foreground),
                    ),
                    Text(
                      '${formatDayLabel(message.time)} · ${formatMessageTime(message.time)}',
                      style: type.bodySmall?.copyWith(
                        color: selected ? foreground : palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MeshbaseSpace.xs),
                Text(
                  message.text,
                  style: type.bodyLarge?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        );
      }

      // Anchor the scroll viewport at the result even with variable row heights.
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (page) => Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  MeshAvatar(
                    seed: title,
                    icon: channel ? Icons.tag : null,
                    size: MeshbaseSpace.xxl,
                  ),
                  const SizedBox(width: MeshbaseSpace.md),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            body: Column(
              children: [
                if (channel)
                  StatusBanner(
                    text: strings.channelWarning,
                    icon: Icons.info_outline,
                  ),
                Expanded(
                  child: CustomScrollView(
                    center: center,
                    anchor: 0.35,
                    slivers: [
                      SliverList.builder(
                        itemCount: index,
                        itemBuilder: (_, i) =>
                            row(page, messages[index - i - 1]),
                      ),
                      SliverList.builder(
                        key: center,
                        itemCount: messages.length - index,
                        itemBuilder: (_, i) => row(page, messages[index + i]),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  minimum: const EdgeInsets.all(MeshbaseSpace.gutter),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(
                        MeshbaseTarget.minSize,
                      ),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline),
                    onPressed: () => Navigator.of(page).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => ThreadRoute(
                          model: widget.model,
                          threadKey: threadKey,
                          controller: widget.controller,
                        ),
                      ),
                    ),
                    label: Text(strings.mapOpenChatAction),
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
    final strings = context.messages;
    const searchBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(MeshbaseRadius.pill)),
      borderSide: BorderSide.none,
    );
    final storeMissing = widget.controller.store == null;
    final error = _error;
    final actions = <Widget>[
      const ManualHelpButton(ManualTopic.search),
      if (widget.controller.store case final store?)
        IconButton(
          tooltip: strings.savedMessages,
          icon: const Icon(Icons.bookmarks_outlined),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<String>(
              builder: (_) => SavedMessages(library: store.library),
            ),
          ),
        ),
      if (!storeMissing)
        IconButton(
          tooltip: strings.searchDay,
          icon: const Icon(Icons.calendar_today_outlined),
          onPressed: _pickDay,
        ),
      if (!storeMissing &&
          (widget.thread == null || widget.thread!.startsWith('channel:')))
        IconButton(
          tooltip: strings.searchChannelSender,
          icon: const Icon(Icons.person_search_outlined),
          onPressed: _pickSender,
        ),
      if (!storeMissing)
        IconButton(
          tooltip: strings.starredMessages,
          isSelected: _starred,
          selectedIcon: const Icon(Icons.star),
          icon: const Icon(Icons.star_outline),
          onPressed: () {
            setState(() => _starred = !_starred);
            unawaited(_search(_query.text));
          },
        ),
    ];
    // Preserve the full-sized tap targets and title. Move the tools together
    // when a back button, title and four actions would compete for space.
    final width =
        MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    final scaledTitle = MediaQuery.textScalerOf(context).scale(21);
    final stacked =
        actions.isNotEmpty &&
        width < 96 + actions.length * 48 + 10 * scaledTitle;
    return Scaffold(
      appBar: AppBar(
        title: widget.thread == null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(strings.searchMessagesTitle, maxLines: 1),
              )
            : Text(
                widget.model.displayTitleFor(widget.thread!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
        actions: stacked ? null : actions,
        bottom: stacked
            ? PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: actions,
                ),
              )
            : null,
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MeshbaseSpace.gutter,
              vertical: MeshbaseSpace.sm,
            ),
            child: TextField(
              controller: _query,
              autofocus: !storeMissing,
              enabled: !storeMissing,
              textInputAction: TextInputAction.search,
              onChanged: _schedule,
              onSubmitted: _submit,
              decoration: InputDecoration(
                hintText: strings.searchMessagesHint,
                prefixIcon: const Icon(Icons.search),
                border: searchBorder,
                enabledBorder: searchBorder,
                focusedBorder: searchBorder.copyWith(
                  borderSide: BorderSide(
                    color: context.palette.accent,
                    width: 1.5,
                  ),
                ),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: strings.clearSearch,
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _query.clear();
                          _schedule('');
                        },
                      ),
              ),
            ),
          ),
          if (_day != null || _sender != null)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: MeshbaseSpace.gutter,
              ),
              child: Row(
                children: [
                  if (_day != null)
                    InputChip(
                      label: Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(_day!),
                      ),
                      onDeleted: () {
                        setState(() => _day = null);
                        unawaited(_search(_query.text));
                      },
                    ),
                  if (_sender != null)
                    InputChip(
                      label: Text(_sender!),
                      onDeleted: () {
                        setState(() => _sender = null);
                        unawaited(_search(_query.text));
                      },
                    ),
                ],
              ),
            ),
          if (_loading && _results.isNotEmpty) const LinearProgressIndicator(),
          Expanded(
            child: storeMissing
                ? EmptyState(
                    icon: Icons.search_off,
                    title: strings.searchUnavailableTitle,
                    body: strings.searchUnavailableBody,
                  )
                : _loading && _results.isEmpty
                ? const LoadingView()
                : error != null
                ? LoadFailure(error: describeError(error), onRetry: _retry)
                : _results.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: _searched
                        ? strings.noMessagesMatch
                        : strings.searchMessagesTitle,
                    body: _searched
                        ? strings.noMessagesMatchBody
                        : strings.searchMessagesHint,
                  )
                : ListView.builder(
                    itemCount: _results.length + (_more ? 1 : 0),
                    itemBuilder: (BuildContext context, int index) {
                      if (index == _results.length) {
                        return TextButton(
                          onPressed: _paging || _loading ? null : _loadMore,
                          child: _paging
                              ? const CircularProgressIndicator()
                              : Text(strings.loadOlderMessages),
                        );
                      }
                      final hit = _results[index];
                      final title = widget.model.displayTitleFor(hit.threadKey);
                      return ListTile(
                        leading: MeshAvatar(
                          seed: title,
                          icon: hit.threadKey.startsWith('channel:')
                              ? Icons.tag
                              : null,
                        ),
                        title: Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text.rich(
                          _excerpt(hit.message.text),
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
