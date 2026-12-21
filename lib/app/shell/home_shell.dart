import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_model.dart';
import '../../core/location/device_location.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../../features/chats/chats_page.dart';
import '../../features/contacts/contacts_page.dart';
import '../../features/map/field_layers.dart';
import '../../features/map/map_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/tools/field_mode_page.dart';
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
      openFieldMode: _openFieldMode,
      model: widget.model,
      controller: widget.controller,
      deviceLocation: widget.deviceLocation,
      mapTileProvider: widget.mapTileProvider,
    ),
  ];
  Widget? _mapPage;
  final _mapKey = GlobalKey<MapPageState>();

  Future<void> _openFieldMode() async {
    final controller = widget.controller;
    if (controller == null) return;
    final tool = await Navigator.push<FieldMapTool>(
      context,
      MaterialPageRoute(
        builder: (_) => FieldModePage(
          radio: controller,
          location:
              widget.deviceLocation ?? const GeolocatorDeviceLocationService(),
        ),
      ),
    );
    if (!mounted || tool == null) return;
    _select(2);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selected == 2)
        _mapKey.currentState?.openFieldTool(
          tool,
          () => mounted && _selected == 2,
        );
    });
  }

  void _select(int index) {
    setState(() {
      _selected = index;
      if (index == 2) {
        _mapPage ??= MapPage(
          key: _mapKey,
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
    final strings = context.messages;
    final size = MediaQuery.sizeOf(context);
    final rail = size.width >= 840 || (size.width >= 600 && size.height < 520);
    final labels =
        MediaQuery.textScalerOf(context).scale(14) <= 19 && size.height >= 480;
    final destinations = [
      (
        strings.tabChats,
        _ChatsIcon(model: widget.model, icon: Icons.forum_outlined),
        _ChatsIcon(model: widget.model, icon: Icons.forum),
      ),
      (
        strings.tabContacts,
        const Icon(Icons.badge_outlined),
        const Icon(Icons.badge),
      ),
      (strings.tabMap, const Icon(Icons.map_outlined), const Icon(Icons.map)),
      (
        strings.tabSettings,
        const Icon(Icons.settings_outlined),
        const Icon(Icons.settings),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: rail,
        child: Row(
          children: [
            if (rail)
              NavigationRail(
                selectedIndex: _selected,
                onDestinationSelected: _select,
                scrollable: true,
                groupAlignment: 0,
                labelType: labels
                    ? NavigationRailLabelType.all
                    : NavigationRailLabelType.none,
                destinations: [
                  for (final (label, icon, selectedIcon) in destinations)
                    NavigationRailDestination(
                      icon: labels
                          ? icon
                          : Tooltip(message: label, child: icon),
                      selectedIcon: labels
                          ? selectedIcon
                          : Tooltip(message: label, child: selectedIcon),
                      label: Text(label),
                    ),
                ],
              )
            else
              const SizedBox.shrink(),
            Expanded(
              child: IndexedStack(
                index: _selected,
                children: [
                  _pages[0],
                  _pages[1],
                  _mapPage ?? const SizedBox.shrink(),
                  _pages[3],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: rail
          ? null
          : NavigationBar(
              selectedIndex: _selected,
              onDestinationSelected: _select,
              animationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : null,
              labelBehavior: MediaQuery.textScalerOf(context).scale(14) > 21
                  ? NavigationDestinationLabelBehavior.alwaysHide
                  : NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (final (label, icon, selectedIcon) in destinations)
                  NavigationDestination(
                    tooltip: label,
                    icon: icon,
                    selectedIcon: selectedIcon,
                    label: label,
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
