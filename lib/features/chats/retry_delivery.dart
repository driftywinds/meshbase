import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/strings.dart';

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
        title: Text(strings.retryDeliverySendAgain),
        scrollable: true,
        content: Text(strings.retryDeliveryThisMessageMightAlreadyHaveArrived),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(strings.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(strings.retryDeliverySendAgain2),
          ),
        ],
      ),
    );
    if (allow != true || !context.mounted) return;
  }
  if (!identical(message, model.messageById(message.id))) return;
  await model.retryMessage(thread, message.id);
}
