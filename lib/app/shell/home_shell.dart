import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/location/device_location.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../../features/chats/chats_page.dart';
import '../../features/contacts/contacts_page.dart';
import '../../features/map/map_page.dart';
import '../../features/settings/settings_page.dart';
import '../theme/meshbase_theme.dart';
import '../widgets/unread_count_badge.dart';

/// The four fixed destinations, in reference order: Chats, Contacts, Map,
/// Settings. Pushed sub-routes hide the bar; the shell does not.
class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.model,
    this.controller,
    this.mapTileProvider,
    this.deviceLocation,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;
  final TileProvider? mapTileProvider;
  final DeviceLocationService? deviceLocation;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selected = 0;
  late final List<Widget> _pages = <Widget>[
    ChatsPage(model: widget.model, controller: widget.controller),
    ContactsPage(model: widget.model, controller: widget.controller),
    const SizedBox.shrink(),
    SettingsPage(
      model: widget.model,
      controller: widget.controller,
      deviceLocation: widget.deviceLocation,
      mapTileProvider: widget.mapTileProvider,
    ),
  ];
  Widget? _mapPage;

  void _select(int index) {
    setState(() {
      _selected = index;
      if (index == 2) {
        _mapPage ??= MapPage(
          model: widget.model,
          controller: widget.controller,
          tileProvider: widget.mapTileProvider,
          deviceLocation: widget.deviceLocation,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _selected,
          children: <Widget>[
            _pages[0],
            _pages[1],
            _mapPage ?? const SizedBox.shrink(),
            _pages[3],
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: _select,
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: _ChatsIcon(model: widget.model, icon: Icons.forum_outlined),
            selectedIcon: _ChatsIcon(model: widget.model, icon: Icons.forum),
            label: Strings.tabChats,
          ),
          const NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon: Icon(Icons.badge),
            label: Strings.tabContacts,
          ),
          const NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: Strings.tabMap,
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: Strings.tabSettings,
          ),
        ],
      ),
    );
  }
}

/// The Chats destination icon, carrying the total of unread messages.
class _ChatsIcon extends StatelessWidget {
  const _ChatsIcon({required this.model, required this.icon});

  final AppModel model;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        var unread = 0;
        for (final entry in model.chatList) {
          unread += model.unreadFor(entry.key);
        }
        return Badge(
          isLabelVisible: unread > 0,
          // Same capped label, style and trimmed line height as the chat-list
          // pill, so both badges agree on the digits and their weight.
          label: UnreadCountLabel(count: unread),
          backgroundColor: context.palette.accent,
          textColor: context.palette.onAccent,
          child: Icon(icon),
        );
      },
    );
  }
}
