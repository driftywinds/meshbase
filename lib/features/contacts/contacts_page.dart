import 'package:material_ui/material_ui.dart';

import '../../app/shell/placeholder_page.dart';
import '../../core/strings.dart';

/// Nodes the user has added or heard, with their type, route and last advert.
class ContactsPage extends StatelessWidget {
  const ContactsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderPage(
      title: Strings.tabContacts,
      headline: Strings.contactsEmptyTitle,
      body: Strings.contactsEmptyBody,
      icon: Icons.badge_outlined,
    );
  }
}
