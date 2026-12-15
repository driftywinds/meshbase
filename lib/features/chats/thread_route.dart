import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'chat_thread_page.dart';

/// The pushed thread screen, kept in step with the live model while open.
class ThreadRoute extends StatefulWidget {
  const ThreadRoute({
    required this.model,
    required this.threadKey,
    this.controller,
    super.key,
  });

  final AppModel model;
  final String threadKey;
  final RadioController? controller;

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
        final cliOnly =
            contact?.type == ContactType.repeater ||
            contact?.type == ContactType.sensor;
        final roomLocked =
            contact != null &&
            contact.type == ContactType.roomServer &&
            !(widget.controller?.isLoggedIn(contact.publicKeyPrefix) ?? false);
        final canSend = !cliOnly && !roomLocked;
        return ChatThreadPage(
          title: widget.model.displayTitleFor(key),
          isChannel: isChannel,
          subtitle: contact?.pathLabel,
          messages: widget.model.messagesFor(key),
          connected: widget.model.connection == RadioConnection.connected,
          composerNotice: cliOnly
              ? Strings.cliOnlyThreadNotice
              : roomLocked
              ? Strings.roomPostNeedsLogin
              : null,
          onSend: canSend
              ? (String text) => widget.model.sendThreadMessage(key, text)
              : null,
        );
      },
    );
  }
}
