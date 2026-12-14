import 'package:material_ui/material_ui.dart';

import '../../app/shell/placeholder_page.dart';
import '../../core/strings.dart';

/// Channel and direct-message conversations. The radio keeps no history, so
/// this tab is backed by the app's own store (see ticket on the message store).
class ChatsPage extends StatelessWidget {
  const ChatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderPage(
      title: Strings.tabChats,
      headline: Strings.chatsEmptyTitle,
      body: Strings.chatsEmptyBody,
      icon: Icons.forum_outlined,
    );
  }
}
