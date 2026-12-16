import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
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
  int _generation = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final generation = ++_generation;
    final query = text.trim();
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _results = const [];
          _searched = false;
        });
      }
      return;
    }
    final results = await widget.controller.store?.searchMessages(query);
    if (!mounted || generation != _generation) return;
    setState(() {
      _results = results ?? const [];
      _searched = true;
    });
  }

  void _open(String threadKey) {
    widget.model.markRead(threadKey);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ThreadRoute(
          model: widget.model,
          threadKey: threadKey,
          controller: widget.controller,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storeMissing = widget.controller.store == null;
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
                    itemCount: _results.length,
                    itemBuilder: (BuildContext context, int index) {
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
                          style: const TextStyle(
                            color: MeshbaseColors.textSecondary,
                          ),
                        ),
                        trailing: Text(
                          formatListTimestamp(hit.message.time),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        onTap: () => _open(hit.threadKey),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
