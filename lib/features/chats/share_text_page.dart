import 'package:material_ui/material_ui.dart';

import '../../app/widgets/adaptive_title.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'composer_drafts.dart';
import 'thread_route.dart';

/// Receiving a share only opens a picker. A user must choose the destination
/// and then explicitly submit the text through the ordinary composer.
class ShareTextPage extends StatelessWidget {
  const ShareTextPage({required this.radio, required this.text, super.key});
  final RadioController radio;
  final String text;
  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final model = radio.model;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final keys = [
          for (final c in model.contacts)
            if (c.type == ContactType.chat) 'contact:${c.id}',
          for (final c in model.channels) 'channel:${c.id}',
        ];
        final library = radio.store?.library ?? ComposerDrafts.session;
        return Scaffold(
          appBar: AppBar(title: AdaptiveTitle(strings.shareTextShareText)),
          body: ListView.builder(
            itemCount: keys.length + 1,
            itemBuilder: (context, index) {
              if (index == 0)
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(text, maxLines: 4, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 16),
                      Text(
                        keys.isEmpty
                            ? strings.shareTextAddAChatContactOrChannel
                            : strings.shareTextChooseAConversationToReviewThe,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                  ),
                );
              final key = keys[index - 1];
              final draft = library.draft(key) ?? '';
              return ListTile(
                leading: Icon(
                  key.startsWith('channel:') ? Icons.tag : Icons.person_outline,
                ),
                title: Text(model.displayTitleFor(key)),
                subtitle: draft.isEmpty
                    ? null
                    : Text(strings.shareTextAppendToExistingDraft),
                onTap: () {
                  library.writeDraft(
                    key,
                    draft.isEmpty ? text : '$draft\n$text',
                  );
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute<void>(
                      builder: (_) => ThreadRoute(
                        model: model,
                        controller: radio,
                        threadKey: key,
                      ),
                    ),
                    (route) => route.isFirst,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
