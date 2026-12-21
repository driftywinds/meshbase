import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/theme/motion.dart';
import '../../app/widgets/main_tab_toolbar.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../app/widgets/meshbase_popup_menu_button.dart';
import '../../app/widgets/secret_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_text_size.dart';
import '../../core/delivery_status_display.dart';
import '../../core/error_text.dart';
import '../../core/location/device_location.dart';
import '../../core/notifications.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/secure_display.dart';
import '../../core/strings.dart';
import '../../core/theme_preference.dart';
import '../../core/toolbar_config.dart';
import '../connect/connect_page.dart';
import '../tools/activity_page.dart';
import '../tools/advanced_tools_page.dart';
import '../tools/cli_console_page.dart';
import '../tools/custom_vars_page.dart';
import '../tools/insights_page.dart';
import '../tools/stats_page.dart';
import 'alert_rules_page.dart';
import 'app_font_tile.dart';
import 'backup_page.dart';
import 'channels_page.dart';
import 'input_dialog.dart';
import 'message_filters_page.dart';
import 'quick_replies_page.dart';
import 'radio_settings_page.dart';

/// Two top tabs: `MeshCore` and `App`.
///
/// MeshCore is the default because the tab exists to drive the radio. The last
/// tab the user opened is stored in the app database, so reopening Settings
/// returns to it; with no stored value the app starts on MeshCore.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.model,
    this.controller,
    this.deviceLocation,
    this.mapTileProvider,
    this.openFieldMode,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  /// Phone-location seam handed to the radio settings location picker.
  final DeviceLocationService? deviceLocation;

  /// Test seam for the picker's map tiles.
  final TileProvider? mapTileProvider;
  final VoidCallback? openFieldMode;

  /// The release tag supplies this at build time; local builds show the
  /// current development version.
  static const String appVersion = String.fromEnvironment(
    'MESHBASE_BUILD',
    defaultValue: '1.4.0',
  );

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(_persistTab);

  @override
  void initState() {
    super.initState();
    unawaited(_restoreTab());
  }

  Future<void> _restoreTab() async {
    final saved = await widget.controller?.store?.loadSettingsTab();
    if (!mounted || saved == null) return;
    _tabs.index = saved;
  }

  void _persistTab() {
    if (_tabs.indexIsChanging) return;
    final store = widget.controller?.store;
    if (store == null) return;
    unawaited(store.saveSettingsTab(_tabs.index));
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_persistTab)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.tabSettings),
        actions: <Widget>[
          MainTabToolbar(model: widget.model, controller: widget.controller),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const <Widget>[
            Tab(text: Strings.meshCoreTab),
            Tab(text: Strings.appTab),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: <Widget>[
          _MeshCoreTab(
            model: widget.model,
            controller: widget.controller,
            deviceLocation: widget.deviceLocation,
            mapTileProvider: widget.mapTileProvider,
            openFieldMode: widget.openFieldMode,
          ),
          _AppTab(model: widget.model, controller: widget.controller),
        ],
      ),
    );
  }
}

class _AppTab extends StatefulWidget {
  const _AppTab({required this.model, this.controller});

  final AppModel model;
  final RadioController? controller;

  @override
  State<_AppTab> createState() => _AppTabState();
}

class _AppTabState extends State<_AppTab> {
  bool _hidePreviews = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPreference());
  }

  Future<void> _loadPreference() async {
    final value = await widget.controller?.store?.loadHidePreviews();
    if (!mounted || value == null) return;
    setState(() => _hidePreviews = value);
  }

  Future<void> _setHidePreviews(bool value) async {
    setState(() => _hidePreviews = value);
    ChatNotifications.hidePreviews = value;
    await widget.controller?.store?.saveHidePreviews(value);
  }

  void _setThemeMode(AppThemeMode mode) {
    if (widget.model.themeMode != mode) unawaited(selectionFeedback(context));
    final controller = widget.controller;
    if (controller == null) {
      widget.model.setThemeMode(mode);
    } else {
      unawaited(controller.setThemeMode(mode));
    }
  }

  void _setAccent(MeshbaseAccent accent) {
    if (widget.model.accent != accent) unawaited(selectionFeedback(context));
    final controller = widget.controller;
    if (controller == null) {
      widget.model.setAccent(accent);
    } else {
      unawaited(controller.setAccent(accent));
    }
  }

  String _themeModeLabel(AppThemeMode mode) => switch (mode) {
    AppThemeMode.dark => Strings.themeDark,
    AppThemeMode.light => Strings.themeLight,
    AppThemeMode.system => Strings.themeSystem,
  };

  String _accentLabel(MeshbaseAccent accent) => switch (accent) {
    MeshbaseAccent.green => Strings.accentGreen,
    MeshbaseAccent.blue => Strings.accentBlue,
    MeshbaseAccent.teal => Strings.accentTeal,
    MeshbaseAccent.amber => Strings.accentAmber,
    MeshbaseAccent.rose => Strings.accentRose,
    MeshbaseAccent.violet => Strings.accentViolet,
  };

  Widget _accentSwatch(BuildContext context, MeshbaseAccent accent) {
    final theme = Theme.of(context);
    final palette = context.palette;
    final colors = MeshbaseAccentColors.of(accent);
    final selected = widget.model.accent == accent;
    final label = _accentLabel(accent);
    final onSwatch = colors.accentFor(theme.brightness) == palette.accent
        ? palette.onAccent
        : ThemeData.estimateBrightnessForColor(
                colors.accentFor(theme.brightness),
              ) ==
              Brightness.dark
        ? MeshbasePalette.dark.onAccent
        : MeshbasePalette.light.onAccent;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          key: ValueKey<String>('theme-accent-${accent.storageKey}'),
          customBorder: const CircleBorder(),
          onTap: () => _setAccent(accent),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.accentFor(theme.brightness),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? palette.textPrimary : palette.outline,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: selected
                ? Icon(Icons.check, size: 20, color: onSwatch)
                : null,
          ),
        ),
      ),
    );
  }

  void _setChatTextSize(ChatTextSize size) {
    final controller = widget.controller;
    if (controller == null) {
      widget.model.setChatTextSize(size);
    } else {
      unawaited(controller.setChatTextSize(size));
    }
  }

  void _setDeliveryStatusDisplay(DeliveryStatusDisplay display) {
    final controller = widget.controller;
    if (controller == null) {
      widget.model.setDeliveryStatusDisplay(display);
    } else {
      unawaited(controller.setDeliveryStatusDisplay(display));
    }
  }

  void _applyToolbarConfig(ToolbarConfig config) {
    final controller = widget.controller;
    if (controller == null) {
      widget.model.setToolbarConfig(config);
    } else {
      unawaited(controller.setToolbarConfig(config));
    }
  }

  void _setToolbarAction(ToolbarAction action, bool selected) {
    _applyToolbarConfig(
      widget.model.toolbarConfig.withToggled(action, selected),
    );
  }

  /// The list shows selected icons in their toolbar order, followed by the
  /// remaining optional icons. Only selected rows carry a drag handle.
  List<ToolbarAction> _toolbarPool() {
    final selected = widget.model.toolbarConfig.actions;
    return <ToolbarAction>[
      ...selected,
      ...ToolbarAction.values.where((ToolbarAction a) => !selected.contains(a)),
    ];
  }

  /// Moves a selected row within the selected block.
  ///
  /// Drag reordering passes new indices after removing the dragged row;
  /// [ReorderableListView] already subtracts one for downward moves. The row
  /// menu and its custom semantics actions pass a destination index directly.
  /// Unselected pool rows trail the selected rows, so clamp the destination
  /// to the selected block: an out-of-block index would make [withOrder]
  /// re-append the moved action instead of placing it where requested.
  void _reorderToolbar(int oldIndex, int newIndex) {
    final config = widget.model.toolbarConfig;
    final selectedCount = config.actions.length;
    if (oldIndex < 0 || oldIndex >= selectedCount) return;
    if (newIndex > selectedCount - 1) return;
    final target = newIndex < 0 ? 0 : newIndex;
    if (target == oldIndex) return;
    final order = List<ToolbarAction>.of(config.actions);
    final moved = order.removeAt(oldIndex);
    order.insert(target, moved);
    _applyToolbarConfig(config.withOrder(order));
  }

  IconData _toolbarIcon(ToolbarAction action) => switch (action) {
    ToolbarAction.bluetooth => Icons.bluetooth,
    ToolbarAction.signalInfo => Icons.signal_cellular_alt,
    ToolbarAction.loraScan => Icons.radar,
  };

  String _toolbarLabel(ToolbarAction action) => switch (action) {
    ToolbarAction.bluetooth => Strings.toolbarBluetoothLabel,
    ToolbarAction.signalInfo => Strings.toolbarSignalLabel,
    ToolbarAction.loraScan => Strings.toolbarScanLabel,
  };

  String _toolbarHintFor(ToolbarAction action) => switch (action) {
    ToolbarAction.bluetooth => Strings.toolbarBluetoothHint,
    ToolbarAction.signalInfo => Strings.toolbarSignalHint,
    ToolbarAction.loraScan => Strings.toolbarScanHint,
  };

  String _chatTextSizeLabel(ChatTextSize size) => switch (size) {
    ChatTextSize.small => Strings.chatTextSizeSmall,
    ChatTextSize.defaultSize => Strings.chatTextSizeDefault,
    ChatTextSize.large => Strings.chatTextSizeLarge,
    ChatTextSize.extraLarge => Strings.chatTextSizeExtraLarge,
  };

  String _deliveryStatusDisplayLabel(DeliveryStatusDisplay display) =>
      switch (display) {
        DeliveryStatusDisplay.compact => Strings.deliveryStatusDisplayCompact,
        DeliveryStatusDisplay.descriptive =>
          Strings.deliveryStatusDisplayDescriptive,
      };

  Future<void> _confirmClearHistory() async {
    final controller = widget.controller;
    if (controller == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(Strings.clearHistoryConfirmTitle),
        content: const Text(Strings.clearHistoryConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            key: const ValueKey<String>('clear-history-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.clearHistoryConfirmAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.clearAllHistory();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(Strings.clearHistoryDone)));
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(Strings.clearHistoryFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (BuildContext context, Widget? _) {
        final canClear = widget.controller != null;
        return ListView(
          padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.gutter,
                MeshbaseSpace.lg,
                MeshbaseSpace.gutter,
                MeshbaseSpace.sm,
              ),
              child: Row(
                children: <Widget>[
                  const MeshLogo(size: 48, excludeFromSemantics: true),
                  const SizedBox(width: MeshbaseSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          Strings.appName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          Strings.appTagline,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: context.palette.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader(Strings.sectionAppearance),
            MeshCard(
              children: <Widget>[
                if (widget.controller case final radio?)
                  ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: const Text('Notification rules'),
                    subtitle: const Text(
                      'Quiet hours, priorities and radio alerts',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AlertRulesPage(radio: radio),
                      ),
                    ),
                  ),
                if (widget.controller?.store case final store?)
                  ListTile(
                    leading: const Icon(Icons.filter_alt_outlined),
                    title: const Text('Message filters'),
                    subtitle: const Text(
                      'Blocked senders, spam rules and hidden messages',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MessageFiltersPage(
                          store: store,
                          model: widget.model,
                        ),
                      ),
                    ),
                  ),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_off_outlined),
                  title: const Text(Strings.hidePreviewsLabel),
                  subtitle: const Text(Strings.hidePreviewsHint),
                  value: _hidePreviews,
                  onChanged: _setHidePreviews,
                ),
                Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        Strings.themeLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      Text(
                        Strings.themeModeHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.sm),
                      Wrap(
                        spacing: MeshbaseSpace.sm,
                        runSpacing: MeshbaseSpace.xs,
                        children: <Widget>[
                          for (final mode in AppThemeMode.values)
                            ChoiceChip(
                              key: ValueKey<String>(
                                'theme-mode-${mode.storageKey}',
                              ),
                              label: Text(_themeModeLabel(mode)),
                              selected: widget.model.themeMode == mode,
                              onSelected: (_) => _setThemeMode(mode),
                            ),
                        ],
                      ),
                      const SizedBox(height: MeshbaseSpace.lg),
                      Text(
                        Strings.accentLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      if (widget.model.accentSeed != null)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Use Android colours'),
                          subtitle: const Text(
                            'Follow your Material You palette.',
                          ),
                          value: widget.model.systemAccent,
                          onChanged: (value) async {
                            try {
                              await widget.controller?.store?.saveSystemAccent(
                                value,
                              );
                              if (mounted) widget.model.setSystemAccent(value);
                            } on Object {
                              if (mounted)
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Could not save appearance.'),
                                  ),
                                );
                            }
                          },
                        ),
                      if (!widget.model.systemAccent ||
                          widget.model.accentSeed == null) ...[
                        Text(
                          Strings.accentHint,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: MeshbaseSpace.sm),
                        Wrap(
                          spacing: MeshbaseSpace.sm,
                          runSpacing: MeshbaseSpace.sm,
                          children: <Widget>[
                            for (final accent in MeshbaseAccent.values)
                              _accentSwatch(context, accent),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SectionHeader(Strings.sectionChat),
            MeshCard(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        Strings.deliveryStatusDisplayLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      Text(
                        Strings.deliveryStatusDisplayHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.sm),
                      Wrap(
                        spacing: MeshbaseSpace.sm,
                        runSpacing: MeshbaseSpace.xs,
                        children: <Widget>[
                          for (final display in DeliveryStatusDisplay.values)
                            ChoiceChip(
                              key: ValueKey<String>(
                                'delivery-status-display-${display.storageKey}',
                              ),
                              label: Text(_deliveryStatusDisplayLabel(display)),
                              selected:
                                  widget.model.deliveryStatusDisplay == display,
                              onSelected: (_) =>
                                  _setDeliveryStatusDisplay(display),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: context.palette.outline),
                Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        Strings.chatTextSizeLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      Text(
                        Strings.chatTextSizeHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.sm),
                      Wrap(
                        spacing: MeshbaseSpace.sm,
                        runSpacing: MeshbaseSpace.xs,
                        children: <Widget>[
                          for (final size in ChatTextSize.values)
                            ChoiceChip(
                              key: ValueKey<String>(
                                'chat-text-size-${size.storageKey}',
                              ),
                              label: Text(_chatTextSizeLabel(size)),
                              selected: widget.model.chatTextSize == size,
                              onSelected: (_) => _setChatTextSize(size),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: context.palette.outline),
                AppFontTile(widget.model),
                Divider(height: 1, color: context.palette.outline),
                if (widget.controller?.store != null)
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('Backup and restore'),
                    subtitle: Text(
                      widget.model.device == null
                          ? 'Connect your radio first'
                          : 'Encrypted local files for this radio',
                    ),
                    enabled: widget.model.device != null,
                    onTap: widget.model.device == null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => BackupPage(
                                owner: widget.model.device!.publicKeyHex,
                                backups: widget.controller!.store!.backups,
                              ),
                            ),
                          ),
                  ),
                if (widget.controller?.store != null)
                  Divider(height: 1, color: context.palette.outline),
                ListTile(
                  key: const ValueKey<String>('clear-history-setting'),
                  enabled: canClear,
                  leading: const Icon(Icons.delete_sweep_outlined),
                  title: const Text(Strings.clearHistoryLabel),
                  subtitle: const Text(Strings.clearHistoryHint),
                  onTap: canClear ? _confirmClearHistory : null,
                ),
              ],
            ),
            const SectionHeader(Strings.sectionToolbar),
            MeshCard(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        Strings.toolbarTitle,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      Text(
                        Strings.toolbarHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: MeshbaseSpace.xs),
                      Text(
                        Strings.toolbarDefaultsHint,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: context.palette.textSecondary),
                      ),
                    ],
                  ),
                ),
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  buildDefaultDragHandles: false,
                  onReorderItem: _reorderToolbar,
                  children: <Widget>[
                    for (var index = 0; index < _toolbarPool().length; index++)
                      _ToolbarIconRow(
                        key: ValueKey<String>(
                          'toolbar-row-${_toolbarPool()[index].name}',
                        ),
                        action: _toolbarPool()[index],
                        index: index,
                        selectedCount:
                            widget.model.toolbarConfig.actions.length,
                        onMove: (int target) => _reorderToolbar(index, target),
                        selected: widget.model.toolbarConfig.isEnabled(
                          _toolbarPool()[index],
                        ),
                        icon: _toolbarIcon(_toolbarPool()[index]),
                        label: _toolbarLabel(_toolbarPool()[index]),
                        hint: _toolbarHintFor(_toolbarPool()[index]),
                        onChanged: _setToolbarAction,
                      ),
                  ],
                ),
              ],
            ),
            if (widget.controller?.store?.library case final library?) ...[
              const SectionHeader('Composer'),
              MeshCard(
                children: <Widget>[
                  ListenableBuilder(
                    listenable: library,
                    builder: (context, _) {
                      Future<void> update(Future<void> result) async {
                        try {
                          await result;
                        } on Object {
                          if (context.mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not save composer setting',
                                ),
                              ),
                            );
                        }
                      }

                      return Column(
                        children: [
                          SwitchListTile(
                            title: const Text('Open keyboard in chats'),
                            subtitle: const Text(
                              'Focus the message field when you open a conversation.',
                            ),
                            value: library.focusComposer,
                            onChanged: (v) =>
                                update(library.setFocusComposer(v)),
                          ),
                          Divider(height: 1, color: context.palette.outline),
                          SwitchListTile(
                            title: const Text('Capitalize sentences'),
                            subtitle: const Text(
                              'Ask your keyboard to capitalize new sentences in chat.',
                            ),
                            value: library.capitalize,
                            onChanged: (v) => update(library.setCapitalize(v)),
                          ),
                          Divider(height: 1, color: context.palette.outline),
                        ],
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.short_text),
                    title: const Text(Strings.templateTitle),
                    subtitle: const Text(Strings.templateSettingsHint),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => QuickRepliesPage(library: library),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SectionHeader(Strings.sectionAbout),
            MeshCard(
              children: <Widget>[
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text(Strings.versionLabel),
                  subtitle: Text(SettingsPage.appVersion),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text(Strings.licencesLabel),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: Strings.appName,
                    applicationVersion: SettingsPage.appVersion,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.gutter + 4,
                MeshbaseSpace.lg,
                MeshbaseSpace.gutter + 4,
                0,
              ),
              child: Text(
                Strings.aboutBody,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One optional toolbar icon: a checkbox for selection and, when selected, a
/// drag handle. Unselected icons stay in the pool below the selected rows and
/// cannot be dragged.
class _ToolbarIconRow extends StatelessWidget {
  const _ToolbarIconRow({
    required this.action,
    required this.index,
    required this.selectedCount,
    required this.onMove,
    required this.selected,
    required this.icon,
    required this.label,
    required this.hint,
    required this.onChanged,
    super.key,
  });

  final ToolbarAction action;
  final int index;
  final int selectedCount;
  final ValueChanged<int> onMove;
  final bool selected;
  final IconData icon;
  final String label;
  final String hint;
  final void Function(ToolbarAction action, bool selected) onChanged;

  @override
  Widget build(BuildContext context) {
    final moveUp = selected && index > 0;
    final moveDown = selected && index < selectedCount - 1;
    void move(int delta) => onMove(index + delta);
    final menu = MeshbasePopupMenuButton<int>(
      key: ValueKey<String>('toolbar-move-${action.name}'),
      tooltip: Strings.moreTooltip,
      padding: EdgeInsets.zero,
      iconSize: MeshbaseTarget.minSize,
      onSelected: move,
      itemBuilder: (BuildContext menuContext) => <PopupMenuEntry<int>>[
        if (moveDown)
          const PopupMenuItem<int>(
            value: 1,
            child: _MoveMenuItem(label: Strings.moveDownAction),
          ),
        if (moveUp)
          const PopupMenuItem<int>(
            value: -1,
            child: _MoveMenuItem(label: Strings.moveUpAction),
          ),
      ],
    );
    return Semantics(
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        if (moveUp)
          const CustomSemanticsAction(label: Strings.moveUpAction): () =>
              move(-1),
        if (moveDown)
          const CustomSemanticsAction(label: Strings.moveDownAction): () =>
              move(1),
      },
      child: ListTile(
        onTap: () => onChanged(action, !selected),
        leading: Checkbox(
          key: ValueKey<String>('toolbar-toggle-${action.name}'),
          value: selected,
          onChanged: (bool? value) => onChanged(action, value ?? false),
        ),
        title: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: context.palette.textSecondary),
            const SizedBox(width: MeshbaseSpace.sm),
            Expanded(child: Text(label)),
          ],
        ),
        subtitle: Text(hint),
        trailing: selected
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ReorderableDragStartListener(
                    index: index,
                    child: SizedBox.square(
                      dimension: MeshbaseTarget.minSize,
                      child: Icon(
                        Icons.drag_handle,
                        key: ValueKey<String>('toolbar-handle-${action.name}'),
                        semanticLabel: Strings.toolbarReorderHint,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  menu,
                ],
              )
            : null,
      ),
    );
  }
}

class _MoveMenuItem extends StatelessWidget {
  const _MoveMenuItem({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      const SizedBox(width: MeshbaseSpace.xs),
      Expanded(child: Text(label)),
    ],
  );
}

class _MeshCoreTab extends StatelessWidget {
  const _MeshCoreTab({
    required this.model,
    this.controller,
    this.deviceLocation,
    this.mapTileProvider,
    this.openFieldMode,
  });

  final AppModel model;
  final RadioController? controller;
  final DeviceLocationService? deviceLocation;
  final TileProvider? mapTileProvider;
  final VoidCallback? openFieldMode;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (BuildContext context, Widget? _) {
        final device = model.device;
        final connected = model.connection == RadioConnection.connected;
        final nodeName = device == null || device.nodeName.trim().isEmpty
            ? null
            : device.nodeName;
        return ListView(
          padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
          children: <Widget>[
            if (device == null)
              const StatusBanner(text: Strings.settingsEmptyBody)
            else if (!connected)
              StatusBanner(
                text: model.reconnectSeconds != null
                    ? Strings.reconnectingIn(model.reconnectSeconds!)
                    : Strings.radioDisconnectedBar,
                icon: Icons.link_off,
                action: model.reconnectSeconds != null && controller != null
                    ? TextButton(
                        onPressed: () => unawaited(controller!.reconnectNow()),
                        child: const Text(Strings.connectNowAction),
                      )
                    : null,
              ),
            if (controller != null && connected && device != null)
              MeshCard(
                margin: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.lg,
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.xs,
                ),
                children: <Widget>[
                  Padding(
                    key: const ValueKey<String>('connected-card-content'),
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      MeshbaseSpace.lg,
                      MeshbaseSpace.sm,
                      MeshbaseSpace.sm,
                      MeshbaseSpace.sm,
                    ),
                    child: Row(
                      key: const ValueKey<String>('connected-card-row'),
                      children: <Widget>[
                        MeshAvatar(
                          seed: nodeName ?? device.name,
                          icon: connectedRadioIcon(controller),
                        ),
                        const SizedBox(width: MeshbaseSpace.md),
                        Expanded(
                          child: Text(
                            Strings.connectedTo(nodeName ?? device.name),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: MeshbaseSpace.sm),
                        IconButton(
                          key: const ValueKey<String>(
                            'connected-card-disconnect',
                          ),
                          tooltip: Strings.disconnectAction,
                          constraints: const BoxConstraints(
                            minWidth: MeshbaseTarget.minSize,
                            minHeight: MeshbaseTarget.minSize,
                          ),
                          icon: const Icon(Icons.link_off),
                          onPressed: () async {
                            if (await confirmRadioDisconnect(context) == true) {
                              await controller!.disconnect();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              )
            else if (controller != null)
              MeshCard(
                margin: const EdgeInsets.fromLTRB(
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.lg,
                  MeshbaseSpace.gutter,
                  MeshbaseSpace.xs,
                ),
                children: <Widget>[
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: MeshbaseSpace.lg,
                      vertical: MeshbaseSpace.xs,
                    ),
                    leading: const MeshAvatar(
                      seed: Strings.connectRadio,
                      icon: Icons.bluetooth,
                    ),
                    title: const Text(Strings.connectRadio),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (BuildContext context) =>
                            ConnectPage(controller: controller!),
                      ),
                    ),
                  ),
                ],
              ),
            if (device != null) ...<Widget>[
              const SectionHeader(Strings.sectionDevice),
              MeshCard(
                children: <Widget>[
                  ValueRow(label: Strings.deviceLabel, value: device.name),
                  ValueRow(
                    label: Strings.firmwareLabel,
                    value: device.firmware,
                  ),
                  ValueRow(
                    label: Strings.nodeNameLabel,
                    value: device.nodeName,
                  ),
                  ValueRow(
                    label: Strings.publicKeyLabel,
                    value: device.publicKeyPrefix,
                    monospace: true,
                  ),
                  ValueRow(
                    label: Strings.connectionLabel,
                    value: switch (model.connection) {
                      RadioConnection.connected => Strings.connected,
                      RadioConnection.disconnected => Strings.disconnected,
                      RadioConnection.connecting => Strings.connecting,
                    },
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionRadio),
              MeshCard(
                children: <Widget>[
                  ValueRow(
                    label: Strings.frequencyLabel,
                    value: device.frequencyLabel,
                  ),
                  ValueRow(
                    label: Strings.bandwidthLabel,
                    value: device.bandwidthLabel,
                  ),
                  ValueRow(
                    label: Strings.spreadingFactorLabel,
                    value: 'SF${device.sf}',
                  ),
                  ValueRow(
                    label: Strings.codingRateLabel,
                    value: '${device.cr}/5',
                  ),
                  ValueRow(
                    label: Strings.txPowerLabel,
                    value: '${device.txPowerDbm} dBm',
                  ),
                  ValueRow(
                    label: Strings.pathHashModeLabel,
                    value: '${device.pathHashMode + 1} byte',
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionBatteryStorage),
              MeshCard(
                children: <Widget>[
                  ValueRow(
                    label: Strings.batteryLabel,
                    value: device.batteryLabel,
                  ),
                  ValueRow(
                    label: Strings.storageLabel,
                    value: device.storageLabel,
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionNetwork),
              MeshCard(
                children: <Widget>[
                  ValueRow(
                    label: Strings.channelSlotsLabel,
                    value: '${device.channelSlots}',
                  ),
                  ValueRow(
                    label: Strings.contactCapLabel,
                    value: '${device.contactCap}',
                  ),
                ],
              ),
            ],
            if (controller != null) ...<Widget>[
              const SectionHeader(Strings.sectionTools),
              MeshCard(
                children: <Widget>[
                  if (openFieldMode case final open?)
                    _ActionTile(
                      icon: Icons.explore_outlined,
                      title: 'Field mode',
                      enabled: true,
                      onTap: open,
                    ),
                  _ActionTile(
                    icon: Icons.monitor_heart_outlined,
                    title: 'Meshbase Insights',
                    enabled: true,
                    onTap: () =>
                        _push(context, InsightsPage(radio: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.tune,
                    title: Strings.radioSettingsTitle,
                    enabled: connected,
                    onTap: () => _push(
                      context,
                      RadioSettingsPage(
                        controller: controller!,
                        deviceLocation: deviceLocation,
                        mapTileProvider: mapTileProvider,
                      ),
                    ),
                  ),
                  _ActionTile(
                    icon: Icons.terminal,
                    title: Strings.cliConsoleTitle,
                    enabled: connected && (device?.supports(14) ?? false),
                    onTap: () =>
                        _push(context, CliConsolePage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.insights,
                    title: Strings.statsTitle,
                    enabled: connected && (device?.supports(8) ?? false),
                    onTap: () =>
                        _push(context, StatsPage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.settings_input_component,
                    title: Strings.customVarsTitle,
                    enabled: connected,
                    onTap: () =>
                        _push(context, CustomVarsPage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.forum_outlined,
                    title: Strings.channelsTitle,
                    enabled: connected,
                    onTap: () =>
                        _push(context, ChannelsPage(controller: controller!)),
                  ),
                  _ActionTile(
                    icon: Icons.build_outlined,
                    title: Strings.advancedToolsTitle,
                    enabled: connected,
                    onTap: () => _push(
                      context,
                      AdvancedToolsPage(controller: controller!),
                    ),
                  ),
                  _ActionTile(
                    icon: Icons.receipt_long_outlined,
                    title: Strings.activityTitle,
                    enabled: true,
                    onTap: () =>
                        _push(context, ActivityPage(controller: controller!)),
                  ),
                ],
              ),
              const SectionHeader(Strings.sectionMaintenance),
              MeshCard(
                children: <Widget>[
                  _ActionTile(
                    icon: Icons.password,
                    title: Strings.pinRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _editPin(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.key,
                    title: Strings.exportPrivateKeyRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _exportKey(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.vpn_key_outlined,
                    title: Strings.importPrivateKeyRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _importKey(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.restart_alt,
                    title: Strings.rebootRow,
                    enabled: connected,
                    chevron: false,
                    onTap: () => _confirmReboot(context, controller!),
                  ),
                  _ActionTile(
                    icon: Icons.delete_forever,
                    title: Strings.factoryResetRow,
                    enabled: connected,
                    chevron: false,
                    destructive: true,
                    onTap: () => _confirmFactoryReset(context, controller!),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (BuildContext context) => page));
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editPin(
    BuildContext context,
    RadioController controller,
  ) async {
    final text = await promptText(
      context,
      title: Strings.pinRow,
      hint: Strings.pinHint,
      keyboardType: TextInputType.number,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      validator: (String value) {
        final pin = int.tryParse(value);
        if (pin == null || (pin != 0 && (pin < 100000 || pin > 999999))) {
          return Strings.invalidValue;
        }
        return null;
      },
    );
    if (text == null) return;
    if (!context.mounted) return;
    final pin = int.tryParse(text);
    if (pin == null || (pin != 0 && (pin < 100000 || pin > 999999))) {
      _snack(context, Strings.invalidValue);
      return;
    }
    final confirm = await promptText(
      context,
      title: Strings.confirmPinTitle,
      hint: Strings.pinHint,
      keyboardType: TextInputType.number,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      validator: (String value) => value != text ? Strings.pinMismatch : null,
    );
    if (confirm == null || !context.mounted) return;
    if (pin == 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text(Strings.disablePinTitle),
          content: const Text(Strings.disablePinBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(Strings.cancelAction),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.palette.danger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(Strings.disablePinAction),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    try {
      await controller.setPin(pin);
      if (context.mounted) _snack(context, Strings.pinTakesEffectAtBoot);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  Future<void> _exportKey(
    BuildContext context,
    RadioController controller,
  ) async {
    try {
      final key = await controller.exportPrivateKey();
      if (!context.mounted) return;
      if (key == null) {
        _snack(context, Strings.disabledFeature);
        return;
      }
      final hex = hexOfBytes(key);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text(Strings.exportPrivateKeyConfirmTitle),
          content: const Text(Strings.exportPrivateKeyConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(Strings.cancelAction),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.palette.danger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(Strings.exportPrivateKeyAction),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      if (!await SecureDisplay.authenticate(Strings.exportedKeyTitle)) {
        if (context.mounted) _snack(context, Strings.screenLockFailed);
        return;
      }
      if (!context.mounted) return;
      await SecureDisplay.protect();
      if (!context.mounted) {
        await SecureDisplay.unprotect();
        return;
      }
      try {
        await showDialog<void>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            scrollable: true,
            title: const Text(Strings.exportedKeyTitle),
            content: SensitiveHex(hex: hex),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text(Strings.closeAction),
              ),
            ],
          ),
        );
      } finally {
        await SecureDisplay.unprotect();
      }
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  Future<void> _importKey(
    BuildContext context,
    RadioController controller,
  ) async {
    final text = await promptText(
      context,
      title: Strings.importPrivateKeyRow,
      hint: Strings.privateKeyHint,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      validator: (String value) => parseHexBytes(value, length: 64) == null
          ? Strings.invalidValue
          : null,
    );
    if (text == null) return;
    if (!context.mounted) return;
    final key = parseHexBytes(text, length: 64);
    if (key == null) {
      _snack(context, Strings.invalidValue);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(Strings.importPrivateKeyConfirmTitle),
        content: const Text(Strings.importPrivateKeyConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.importPrivateKeyAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final ok = await controller.importPrivateKey(key);
      if (context.mounted) {
        _snack(context, ok ? Strings.changeApplied : Strings.disabledFeature);
      }
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  Future<void> _confirmReboot(
    BuildContext context,
    RadioController controller,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(Strings.rebootConfirmTitle),
        content: const Text(Strings.rebootConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.rebootRow),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await controller.reboot();
      if (context.mounted) _snack(context, Strings.commandSent);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }

  Future<void> _confirmFactoryReset(
    BuildContext context,
    RadioController controller,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(Strings.factoryResetConfirmTitle),
        content: const Text(Strings.factoryResetConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(Strings.cancelAction),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(Strings.factoryResetRow),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await controller.factoryReset();
      if (context.mounted) _snack(context, Strings.commandSent);
    } on Object catch (error) {
      if (context.mounted) _snack(context, describeError(error));
    }
  }
}

/// A tappable settings row. A row that needs a connected radio is dimmed, and
/// does nothing, while the radio is away.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.enabled,
    required this.onTap,
    this.chevron = true,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final bool enabled;
  final VoidCallback onTap;
  final bool chevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      iconColor: destructive ? context.palette.danger : null,
      textColor: destructive ? context.palette.danger : null,
      title: Text(title),
      trailing: chevron ? const Icon(Icons.chevron_right) : null,
      enabled: enabled,
      onTap: enabled ? onTap : null,
    );
  }
}
