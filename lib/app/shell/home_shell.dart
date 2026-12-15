import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../../features/chats/chats_page.dart';
import '../../features/contacts/contacts_page.dart';
import '../../features/map/map_page.dart';
import '../../features/settings/settings_page.dart';

/// The four fixed destinations, in reference order: Chats, Contacts, Map,
/// Settings. Pushed sub-routes hide the bar; the shell does not.
class HomeShell extends StatefulWidget {
  const HomeShell({required this.model, this.controller, super.key});

  final AppModel model;
  final RadioController? controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selected = 0;
  late final List<Widget> _pages = <Widget>[
    ChatsPage(model: widget.model, controller: widget.controller),
    ContactsPage(model: widget.model, controller: widget.controller),
    const MapPage(),
    SettingsPage(model: widget.model, controller: widget.controller),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _selected, children: _pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: (int index) => setState(() => _selected = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum),
            label: Strings.tabChats,
          ),
          NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon: Icon(Icons.badge),
            label: Strings.tabContacts,
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: Strings.tabMap,
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: Strings.tabSettings,
          ),
        ],
      ),
    );
  }
}
