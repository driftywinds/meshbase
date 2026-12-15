import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import 'chat_thread_page.dart';

/// The pushed thread screen, kept in step with the live model while open.
class ThreadRoute extends StatefulWidget {
  const ThreadRoute({required this.model, required this.threadKey, super.key});

  final AppModel model;
  final String threadKey;

  @override
  State<ThreadRoute> createState() => _ThreadRouteState();
}

class _ThreadRouteState extends State<ThreadRoute> {
  @override
  void initState() {
    super.initState();
    widget.model.activeThread = widget.threadKey;
    widget.model.markRead(widget.threadKey);
  }

  @override
  void dispose() {
    if (widget.model.activeThread == widget.threadKey) {
      widget.model.activeThread = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final key = widget.threadKey;
        final isChannel = widget.model.isChannelThread(key);
        final contact = isChannel
            ? null
            : widget.model.contactById(key.substring('contact:'.length));
        return ChatThreadPage(
          title: widget.model.displayTitleFor(key),
          isChannel: isChannel,
          subtitle: contact?.pathLabel,
          messages: widget.model.messagesFor(key),
          connected: widget.model.connection == RadioConnection.connected,
          onSend: (String text) => widget.model.sendThreadMessage(key, text),
        );
      },
    );
  }
}
