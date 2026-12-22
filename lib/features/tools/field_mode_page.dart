import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/location/coordinates.dart';
import '../../core/location/device_location.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../chats/share_text_page.dart';
import '../chats/thread_route.dart';
import '../contacts/contact_detail_page.dart';
import '../contacts/heard_page.dart';
import '../map/device_location_feedback.dart';
import '../map/field_layers.dart';
import '../map/map_declutter.dart';
import 'field_awake.dart';

Future<void> _savePrivate(FieldPin pin) async =>
    FieldStore.add(await FieldStore.open(), pin);

/// Session-only dashboard. Looking at it never queries the phone or the radio.
class FieldModePage extends StatefulWidget {
  const FieldModePage({
    required this.radio,
    required this.location,
    this.savePin = _savePrivate,
    super.key,
  });
  final RadioController radio;
  final DeviceLocationService location;
  final Future<void> Function(FieldPin pin) savePin;
  @override
  State<FieldModePage> createState() => _FieldModePageState();
}

class _FieldModePageState extends State<FieldModePage>
    with WidgetsBindingObserver {
  AppModel get model => widget.radio.model;
  bool awake = false, locating = false, reading = false;
  int locationRequest = 0;
  DeviceLocationFix? fix;
  bool savingPin = false;
  String? pinLabel;
  ({int generation, int mv, DateTime time})? battery;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(() {
        locationRequest++;
        locating = false;
        fix = null;
      });
    }
  }

  Future<void> _locate() async {
    final request = ++locationRequest;
    setState(() {
      locating = true;
      pinLabel = null;
      fix = null;
    });
    DeviceLocationResult result;
    try {
      result = await widget.location.current();
      if (result is DeviceLocationFix &&
          (!result.lat.isFinite ||
              !result.lon.isFinite ||
              result.lat.abs() > 90 ||
              result.lon.abs() > 180)) {
        result = DeviceLocationUnavailable(strings.fieldModeInvalidCoordinates);
      }
    } on Object {
      result = DeviceLocationUnavailable(
        strings.fieldModeCouldNotReadPhonePosition,
      );
    }
    if (!mounted || request != locationRequest) return;
    setState(() => locating = false);
    if (ModalRoute.isCurrentOf(context) != true) return;
    if (result case final DeviceLocationFix point) {
      setState(() => fix = point);
    } else {
      showDeviceLocationFailure(context, result, widget.location);
    }
  }

  Future<void> _pin(DeviceLocationFix point) async {
    if (savingPin || point != fix || pinLabel != null) return;
    final request = locationRequest;
    setState(() => savingPin = true);
    final label = 'Field · ${formatDateTime(DateTime.now())}';
    try {
      await widget.savePin((label: label, point: LatLng(point.lat, point.lon)));
      if (mounted && request == locationRequest && point == fix)
        setState(() => pinLabel = label);
    } on Object {
      if (mounted && request == locationRequest)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.fieldModeCouldNotSaveTheWaypointTry)),
        );
    } finally {
      if (mounted) setState(() => savingPin = false);
    }
  }

  Future<void> _share(DeviceLocationFix point) async {
    final coords = formatCoordinates(point.lat, point.lon);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(strings.fieldModeSharePhoneCoordinates),
        content: Text(strings.fieldModeChooseAChatToSaveThese(coords)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.fieldModeChooseChat),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true || fix != point) return;
    await _push(ShareTextPage(radio: widget.radio, text: coords));
  }

  Future<void> _battery() async {
    final generation = model.linkGeneration;
    setState(() => reading = true);
    try {
      final stats = await widget.radio.getStats(0);
      if (stats is! CoreStats || stats.batteryMv <= 0)
        throw StateError(strings.fieldModeNoVoltage);
      if (mounted && generation == model.linkGeneration)
        setState(
          () => battery = (
            generation: generation,
            mv: stats.batteryMv,
            time: DateTime.now(),
          ),
        );
    } on Object {
      if (mounted &&
          generation == model.linkGeneration &&
          ModalRoute.isCurrentOf(context) == true)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.fieldModeCouldNotRefreshRadioVoltage)),
        );
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  Future<void> _push(Widget page) =>
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

  Widget _section(
    String title, {
    required List<Widget> children,
    bool first = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionHeader(
          title,
          topPadding: first ? MeshbaseSpace.sm : MeshbaseSpace.xl,
        ),
        MeshCard(children: children),
      ],
    );
  }

  Widget _padded(
    Widget child, {
    EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(
      MeshbaseSpace.lg,
      MeshbaseSpace.xs,
      MeshbaseSpace.lg,
      MeshbaseSpace.xs,
    ),
  }) => Padding(padding: padding, child: child);

  Widget _action({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    bool filled = false,
  }) {
    final theme = Theme.of(context);
    final palette = context.palette;
    const minimumSize = Size.fromHeight(56);
    const padding = EdgeInsets.symmetric(horizontal: MeshbaseSpace.lg);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MeshbaseRadius.md),
    );
    final Widget button = filled
        ? FilledButton.icon(
            key: key,
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              minimumSize: minimumSize,
              padding: padding,
              shape: shape,
              textStyle: theme.textTheme.titleMedium,
            ),
            icon: Icon(icon, size: 22),
            label: Text(label),
          )
        : OutlinedButton.icon(
            key: key,
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              minimumSize: minimumSize,
              padding: padding,
              shape: shape,
              side: BorderSide(color: palette.outlineStrong),
              foregroundColor: palette.textPrimary,
              disabledForegroundColor: palette.textSecondary,
              textStyle: theme.textTheme.titleMedium,
            ),
            icon: Icon(icon, size: 22),
            label: Text(label),
          );
    return _padded(
      button,
      padding: const EdgeInsets.symmetric(
        horizontal: MeshbaseSpace.lg,
        vertical: MeshbaseSpace.md,
      ),
    );
  }

  Widget _connection() {
    final theme = Theme.of(context);
    final palette = context.palette;
    final connected = model.connection == RadioConnection.connected;
    final link = widget.radio.usbLink
        ? strings.fieldModeUSB
        : widget.radio.manualLink
        ? strings.fieldModeTCP
        : strings.toolbarBluetoothLabel;
    final state = switch (model.connection) {
      RadioConnection.connected => strings.fieldModeConnected(link),
      RadioConnection.disconnected => strings.disconnected,
      RadioConnection.connecting => strings.fieldModeConnecting,
    };
    final device = model.device;
    final sample = battery?.generation == model.linkGeneration ? battery : null;
    final mv = sample?.mv ?? device?.batteryMv ?? 0;
    return _section(
      strings.connectionLabel,
      first: true,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.lg,
            MeshbaseSpace.md,
            MeshbaseSpace.lg,
            MeshbaseSpace.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 6, right: MeshbaseSpace.sm),
                child: StatusDot(
                  color: connected ? palette.accent : palette.textSecondary,
                  size: 10,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: <Widget>[
                    Text(state, style: theme.textTheme.titleMedium),
                    if (device != null)
                      Text(
                        '${device.nodeName} · ${device.name}',
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (connected) ...<Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ValueRow(
                label: strings.batteryLabel,
                value: mv > 0
                    ? formatVolts(mv)
                    : strings.fieldModeVoltageUnavailable,
              ),
              if (mv > 0)
                _padded(
                  Text(
                    sample == null
                        ? strings.fieldModeRadioBatteryLastDeviceInfo
                        : strings.fieldModeRadioBattery(
                            formatDateTime(sample.time),
                          ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.textSecondary,
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(
                    MeshbaseSpace.lg,
                    0,
                    MeshbaseSpace.lg,
                    MeshbaseSpace.sm,
                  ),
                ),
            ],
          ),
          _action(
            key: const ValueKey<String>('field-mode-refresh'),
            icon: Icons.refresh,
            label: reading
                ? strings.fieldModeReadingVoltage
                : strings.fieldModeRefreshVoltage,
            onPressed: reading ? null : _battery,
          ),
        ] else
          _padded(
            Text(
              strings.fieldModeLiveRadioReadingsUnavailableSavedMaps,
              style: theme.textTheme.bodyMedium,
            ),
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.xs,
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
            ),
          ),
      ],
    );
  }

  Widget _activity() {
    final theme = Theme.of(context);
    final palette = context.palette;
    final now = DateTime.now();
    final latest = model.heardNodes
        .where(
          (n) =>
              n.appObserved &&
              n.radioId.toLowerCase() ==
                  model.device?.publicKeyHex.toLowerCase() &&
              n.lastObservedAt > 0 &&
              !n.lastObservedTime.isAfter(now),
        )
        .firstOrNull;
    return _section(
      strings.fieldModeMeshActivity,
      children: <Widget>[
        if (latest == null)
          _padded(
            Text(
              strings.fieldModeNoAdvertsRecordedByThisPhone,
              style: theme.textTheme.bodyMedium,
            ),
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MeshbaseSpace.xs,
              children: <Widget>[
                Text(
                  strings.fieldModeLatestAdvert(
                    formatDateTime(latest.lastObservedTime),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
                if (latest.name.isNotEmpty)
                  Text(latest.name, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
        ListTile(
          key: const ValueKey<String>('field-mode-heard'),
          minTileHeight: 56,
          leading: const Icon(Icons.hearing),
          title: Text(strings.heardTitle),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: () => _push(HeardPage(model: model, controller: widget.radio)),
        ),
      ],
    );
  }

  Widget _position() {
    final theme = Theme.of(context);
    final palette = context.palette;
    final point = fix;
    final accuracy = point?.accuracyMeters;
    final meta = theme.textTheme.bodySmall?.copyWith(
      color: palette.textSecondary,
    );
    return _section(
      strings.fieldModePhoneLocation,
      children: <Widget>[
        if (point != null) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
              MeshbaseSpace.lg,
              MeshbaseSpace.xs,
            ),
            child: SelectableText(
              formatCoordinates(point.lat, point.lon),
              style: theme.textTheme.titleMedium,
            ),
          ),
          _padded(
            Text(
              accuracy != null && accuracy.isFinite && accuracy > 0
                  ? strings.fieldModeReportedAccuracyM(accuracy.ceil())
                  : strings.fieldModeAccuracyUnavailable,
              style: meta,
            ),
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.xs,
              MeshbaseSpace.lg,
              MeshbaseSpace.xs,
            ),
          ),
          if (point.timestamp case final time?)
            _padded(
              Text(strings.fieldModeFix(formatDateTime(time)), style: meta),
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.lg,
                MeshbaseSpace.xs,
                MeshbaseSpace.lg,
                MeshbaseSpace.xs,
              ),
            ),
          if (point.lat.abs() > kMapWebMercatorMaxLatitude)
            _padded(
              Text(
                strings.fieldModeOutsideTheSupportedMapArea,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.warning,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.lg,
                MeshbaseSpace.xs,
                MeshbaseSpace.lg,
                MeshbaseSpace.md,
              ),
            )
          else if (pinLabel case final saved?)
            _padded(
              Semantics(
                liveRegion: true,
                child: Text(
                  strings.fieldModeSavedOnThisPhone(saved),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(
                MeshbaseSpace.lg,
                MeshbaseSpace.xs,
                MeshbaseSpace.lg,
                MeshbaseSpace.xs,
              ),
            )
          else
            _action(
              key: const ValueKey<String>('field-mode-save-waypoint'),
              icon: Icons.add_location_alt_outlined,
              label: savingPin
                  ? strings.profileTransferSaving
                  : strings.fieldLayersSavePrivateWaypoint,
              onPressed: savingPin ? null : () => _pin(point),
            ),
          _action(
            key: const ValueKey<String>('field-mode-share'),
            icon: Icons.share_location_outlined,
            label: strings.fieldModeShareCoordinates,
            onPressed: () => _share(point),
          ),
        ] else
          _padded(
            Text(
              strings.fieldModeOneReadingOnRequestNoTracking,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
              MeshbaseSpace.lg,
              MeshbaseSpace.xs,
            ),
          ),
        _action(
          key: const ValueKey<String>('field-mode-locate'),
          icon: Icons.my_location,
          label: locating
              ? strings.fieldModeLocating
              : point == null
              ? strings.fieldModeGetLocation
              : strings.fieldModeUpdateLocation,
          onPressed: locating ? null : _locate,
          filled: true,
        ),
        if (point != null)
          _action(
            key: const ValueKey<String>('field-mode-clear'),
            icon: Icons.clear,
            label: strings.fieldModeClearLocation,
            onPressed: () => setState(() => fix = null),
          ),
      ],
    );
  }

  Widget _tools() {
    final tiles = <Widget>[
      for (final (icon, label, tool) in [
        (
          Icons.offline_pin_outlined,
          strings.mapOfflineMaps,
          FieldMapTool.offlineMaps,
        ),
        (
          Icons.flag_outlined,
          strings.fieldLayersPrivateWaypoints,
          FieldMapTool.waypoint,
        ),
        (Icons.route_outlined, strings.fieldLayersTrails, FieldMapTool.trails),
        (Icons.radar, strings.fieldModeCoverage, FieldMapTool.coverage),
      ])
        _FieldToolTile(
          key: ValueKey<String>('field-tool-${tool.name}'),
          icon: icon,
          label: label,
          onTap: () => Navigator.pop(context, tool),
        ),
    ];
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final Widget grid;
    if (largeText) {
      grid = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MeshbaseSpace.sm,
        children: tiles,
      );
    } else {
      grid = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MeshbaseSpace.sm,
        children: <Widget>[
          for (var row = 0; row < tiles.length; row += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: MeshbaseSpace.sm,
                children: <Widget>[
                  Expanded(child: tiles[row]),
                  Expanded(child: tiles[row + 1]),
                ],
              ),
            ),
        ],
      );
    }
    return _section(
      strings.fieldModeMapTools,
      children: <Widget>[
        Padding(padding: const EdgeInsets.all(MeshbaseSpace.sm), child: grid),
      ],
    );
  }

  Widget _favourites() {
    final theme = Theme.of(context);
    final palette = context.palette;
    final contacts = model.contacts.where((c) => c.favourite).toList();
    return _section(
      strings.fieldModeFavourites,
      children: <Widget>[
        if (contacts.isEmpty)
          _padded(
            Text(
              strings.fieldModeStarAContactToSeeIt,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.textSecondary,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
              MeshbaseSpace.lg,
              MeshbaseSpace.md,
            ),
          ),
        for (final c in contacts)
          ListTile(
            key: ValueKey<String>('field-favourite-${c.id}'),
            minTileHeight: 56,
            leading: Icon(
              c.type == ContactType.chat
                  ? Icons.chat_bubble_outline
                  : Icons.person_outline,
            ),
            title: Text(c.displayName),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () => _push(
              c.type == ContactType.chat
                  ? ThreadRoute(
                      model: model,
                      controller: widget.radio,
                      threadKey: c.key,
                    )
                  : ContactDetailPage(
                      model: model,
                      controller: widget.radio,
                      contactId: c.id,
                    ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return FieldAwake(
      enabled: awake,
      onError: () => setState(() => awake = false),
      child: Scaffold(
        appBar: AppBar(
          title: AdaptiveTitle(strings.settingsFieldMode),
          actions: const [ManualHelpButton(ManualTopic.fieldMode)],
          leading: IconButton(
            tooltip: strings.fieldModeExitFieldMode,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: model,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: MeshbaseSpace.xxl),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _connection(),
                      _activity(),
                      _position(),
                      _tools(),
                      _favourites(),
                      MeshCard(
                        margin: const EdgeInsets.fromLTRB(
                          MeshbaseSpace.gutter,
                          MeshbaseSpace.xl,
                          MeshbaseSpace.gutter,
                          MeshbaseSpace.xs,
                        ),
                        children: <Widget>[
                          SwitchListTile(
                            key: const ValueKey<String>('field-awake-switch'),
                            minTileHeight: 56,
                            title: Text(strings.fieldModeKeepScreenAwake),
                            subtitle: Text(
                              strings.fieldModeOnlyWhileThisDashboardIsVisible,
                            ),
                            value: awake,
                            onChanged: (value) => setState(() => awake = value),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A large map-tool tile. Its two-column grid falls back to one column when
/// the text scale leaves no room for two labels side by side.
class _FieldToolTile extends StatelessWidget {
  const _FieldToolTile({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MeshbaseRadius.md),
        side: BorderSide(color: palette.outlineStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MeshbaseSpace.md,
              vertical: MeshbaseSpace.sm,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 26, color: palette.textPrimary),
                const SizedBox(height: MeshbaseSpace.xs),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
