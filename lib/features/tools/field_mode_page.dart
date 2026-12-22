import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/app_model.dart';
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
    final label = 'Field · ${_time(DateTime.now())}';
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

  String _time(DateTime time) {
    final local = MaterialLocalizations.of(context);
    final t = time.toLocal();
    return '${local.formatShortDate(t)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(t), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }

  Widget _button(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    bool primary = false,
  }) {
    final palette = context.palette;
    final child = Row(
      children: [
        Icon(icon, size: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
    const size = Size.fromHeight(60);
    const padding = EdgeInsets.symmetric(vertical: 14, horizontal: 16);
    if (primary)
      return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(minimumSize: size, padding: padding),
        child: child,
      );
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        padding: padding,
        foregroundColor: palette.textPrimary,
        side: BorderSide(color: palette.textPrimary, width: 1.5),
      ),
      child: child,
    );
  }

  Widget _panel(String title, List<Widget> children) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.outlineStrong, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: palette.textPrimary,
                ),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _status() {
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
    return _panel(state, [
      if (connected) ...[
        if (device != null) Text('${device.nodeName} · ${device.name}'),
        Text(
          mv > 0
              ? '${(mv / 1000).toStringAsFixed(2)} V'
              : strings.fieldModeVoltageUnavailable,
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        if (mv > 0)
          Text(
            sample == null
                ? strings.fieldModeRadioBatteryLastDeviceInfo
                : strings.fieldModeRadioBattery(_time(sample.time)),
          ),
        _button(
          Icons.refresh,
          reading
              ? strings.fieldModeReadingVoltage
              : strings.fieldModeRefreshVoltage,
          reading ? null : _battery,
        ),
      ] else
        Text(strings.fieldModeLiveRadioReadingsUnavailableSavedMaps),
    ]);
  }

  Widget _position() {
    final point = fix;
    final accuracy = point?.accuracyMeters;
    return _panel(strings.fieldModePhoneLocation, [
      if (point != null) ...[
        SelectableText(
          formatCoordinates(point.lat, point.lon),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          accuracy != null && accuracy.isFinite && accuracy > 0
              ? strings.fieldModeReportedAccuracyM(accuracy.ceil())
              : strings.fieldModeAccuracyUnavailable,
        ),
        if (point.timestamp case final time?)
          Text(strings.fieldModeFix(_time(time))),
        if (point.lat.abs() > kMapWebMercatorMaxLatitude)
          Text(strings.fieldModeOutsideTheSupportedMapArea)
        else if (pinLabel case final saved?)
          Semantics(
            liveRegion: true,
            child: Text(strings.fieldModeSavedOnThisPhone(saved)),
          )
        else
          _button(
            Icons.add_location_alt_outlined,
            savingPin
                ? strings.profileTransferSaving
                : strings.fieldLayersSavePrivateWaypoint,
            savingPin ? null : () => _pin(point),
            primary: true,
          ),
        _button(
          Icons.share_location_outlined,
          strings.fieldModeShareCoordinates,
          () => _share(point),
        ),
      ] else
        Text(strings.fieldModeOneReadingOnRequestNoTracking),
      _button(
        Icons.my_location,
        locating
            ? strings.fieldModeLocating
            : point == null
            ? strings.fieldModeGetLocation
            : strings.fieldModeUpdateLocation,
        locating ? null : _locate,
        primary: point == null,
      ),
      if (point != null)
        _button(
          Icons.clear,
          strings.fieldModeClearLocation,
          () => setState(() => fix = null),
        ),
    ]);
  }

  Widget _activity() {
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
    return _panel(strings.fieldModeMeshActivity, [
      if (latest == null)
        Text(strings.fieldModeNoAdvertsRecordedByThisPhone)
      else ...[
        Text(strings.fieldModeLatestAdvert(_time(latest.lastObservedTime))),
        if (latest.name.isNotEmpty)
          Text(latest.name, style: Theme.of(context).textTheme.titleMedium),
      ],
      _button(
        Icons.hearing,
        strings.heardTitle,
        () => _push(HeardPage(model: model, controller: widget.radio)),
      ),
    ]);
  }

  Widget _tools() => _panel(strings.fieldModeMapTools, [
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
      _button(icon, label, () => Navigator.pop(context, tool)),
  ]);

  Widget _favourites() {
    final contacts = model.contacts.where((c) => c.favourite).toList();
    return _panel(strings.fieldModeFavourites, [
      if (contacts.isEmpty) Text(strings.fieldModeStarAContactToSeeIt),
      for (final c in contacts)
        _button(
          c.type == ContactType.chat
              ? Icons.chat_bubble_outline
              : Icons.person_outline,
          c.displayName,
          () => _push(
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
    ]);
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 17,
                      color: context.palette.textPrimary,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        _status(),
                        SwitchListTile(
                          title: Text(strings.fieldModeKeepScreenAwake),
                          subtitle: Text(
                            strings.fieldModeOnlyWhileThisDashboardIsVisible,
                          ),
                          value: awake,
                          onChanged: (value) => setState(() => awake = value),
                        ),
                        _position(),
                        _tools(),
                        _activity(),
                        _favourites(),
                      ],
                    ),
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
