import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/chat_message.dart';

Future<void> reviewRetry(
  BuildContext context,
  AppModel model,
  String thread,
  ChatMessageView message,
) async {
  if (message.status?.uncertain == true) {
    final allow = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Send again?'),
        scrollable: true,
        content: const Text(
          'This message might already have arrived. Sending again could create a duplicate.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Send again'),
          ),
        ],
      ),
    );
    if (allow != true || !context.mounted) return;
  }
  if (!identical(message, model.messageById(message.id))) return;
  await model.retryMessage(thread, message.id);
}
