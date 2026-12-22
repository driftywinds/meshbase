import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/location/coordinates.dart';
import '../../core/location/device_location.dart';
import '../../core/strings.dart';
import 'device_location_feedback.dart';
import 'map_tiles.dart';
import 'quick_region.dart';

/// Full-screen map picker for the radio's advertised location.
///
/// The chosen point is the map centre, shown by a fixed crosshair. Popping
/// with a `LatLng` is the only way to confirm a choice; the AppBar back button
/// pops with `null` and changes nothing.
///
/// It lives in the map feature (rather than settings) so the shared tile
/// configuration, attribution, device-location feedback and the radio settings
/// caller all use one map implementation.
class LocationPickerPage extends StatefulWidget {
  const LocationPickerPage({
    required this.service,
    this.initialLocation,
    this.areaPicker,
    this.tileProvider,
    this.mapController,
    this.coordinateEntry,
    super.key,
  });

  /// Phone-location seam. Tests inject a fake so no plugin channel is used.
  final DeviceLocationService service;

  /// The radio's currently advertised position when it has one. When null the
  /// picker opens on the same world default as the Map tab's empty map
  /// (`0, 0` at minimum zoom); it never asks for the phone's permission just
  /// because the screen opened.
  final LatLng? initialLocation;
  final AreaPlan? areaPicker;

  /// Test seam for offline tiles; production uses OpenStreetMap.
  final TileProvider? tileProvider;

  /// Test seam for reading the camera; the page owns one if omitted.
  final MapController? mapController;

  /// Optional type-in entry opened by "Enter manually". The settings page
  /// supplies its unit-aware dialog that starts empty when the radio has no
  /// advertised location; without a seam the picker uses its own
  /// centre-based manual dialog.
  final Future<LatLng?> Function(BuildContext context, LatLng? initial)?
  coordinateEntry;

  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage>
    with SingleTickerProviderStateMixin {
  static const Duration _moveDuration = Duration(milliseconds: 300);

  late final TileProvider _tileProvider =
      widget.tileProvider ?? defaultMapTileProvider();
  late final MapController _mapController =
      widget.mapController ?? MapController();
  late final bool _ownsMapController = widget.mapController == null;
  late final AnimationController _moveController = AnimationController(
    vsync: this,
    duration: _moveDuration,
  );

  late LatLng _center;
  late double _zoom;
  bool _locating = false;
  int _locationRequest = 0;
  bool _tileError = false;
  LatLng? _moveFrom;
  LatLng? _moveTo;
  double? _moveFromZoom;
  double? _moveToZoom;

  @override
  void initState() {
    super.initState();
    _center = widget.initialLocation ?? const LatLng(0, 0);
    _zoom = widget.initialLocation == null ? kMapMinZoom : kMapCentredZoom;
    if (widget.areaPicker case final plan?)
      _zoom = plan.detail.zoom - math.log(plan.size.side) / math.ln2 - 0.6;
    _moveController.addListener(_onMoveTick);
  }

  @override
  void dispose() {
    _moveController
      ..removeListener(_onMoveTick)
      ..dispose();
    if (_ownsMapController) _mapController.dispose();
    super.dispose();
  }

  void _onMapReady() {
    final camera = _mapController.camera;
    if (!mounted) return;
    setState(() {
      _center = camera.center;
      _zoom = camera.zoom;
    });
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture) _stopMoving();
    if (!mounted) return;
    final center = camera.center;
    if (center == _center && camera.zoom == _zoom) return;
    setState(() {
      _center = center;
      _zoom = camera.zoom;
    });
  }

  void _onMapTap(TapPosition _, LatLng point) {
    _stopMoving();
    _mapController.move(point, _mapController.camera.zoom);
  }

  void _stopMoving() {
    // User input takes precedence over a pending device location request.
    if (_locating) {
      _locationRequest++;
      setState(() => _locating = false);
    }
    if (_moveController.isAnimating) _moveController.stop();
    _moveFrom = null;
    _moveTo = null;
    _moveFromZoom = null;
    _moveToZoom = null;
  }

  void _animateTo(LatLng target, {required double zoom}) {
    final camera = _mapController.camera;
    final targetZoom = zoom.clamp(kMapMinZoom, kMapMaxZoom).toDouble();
    _moveFrom = camera.center;
    _moveTo = target;
    _moveFromZoom = camera.zoom;
    _moveToZoom = targetZoom;
    _moveController
      ..stop()
      ..value = 0
      ..forward();
  }

  void _onMoveTick() {
    final from = _moveFrom;
    final to = _moveTo;
    final fromZoom = _moveFromZoom;
    final toZoom = _moveToZoom;
    if (from == null || to == null || fromZoom == null || toZoom == null) {
      return;
    }
    final t = Curves.easeInOutCubic.transform(_moveController.value);
    _mapController.move(
      LatLng(
        from.latitude + (to.latitude - from.latitude) * t,
        from.longitude + (to.longitude - from.longitude) * t,
      ),
      fromZoom + (toZoom - fromZoom) * t,
    );
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    _stopMoving();
    final request = ++_locationRequest;
    setState(() => _locating = true);
    final result = await widget.service.current();
    if (!mounted || request != _locationRequest) return;
    setState(() => _locating = false);
    switch (result) {
      case DeviceLocationFix(:final lat, :final lon):
        _animateTo(LatLng(lat, lon), zoom: math.max(_zoom, kMapCentredZoom));
      case DeviceLocationPermissionDenied():
      case DeviceLocationServiceDisabled():
      case DeviceLocationUnavailable():
        showDeviceLocationFailure(context, result, widget.service);
    }
  }

  Future<void> _enterManually() async {
    _stopMoving();
    final entry = widget.coordinateEntry;
    final picked = entry != null
        ? await entry(context, widget.initialLocation)
        : await showDialog<LatLng>(
            context: context,
            builder: (BuildContext dialogContext) =>
                _ManualLocationDialog(initial: _center),
          );
    if (picked == null || !mounted) return;
    _animateTo(picked, zoom: math.max(_zoom, kMapCentredZoom));
  }

  void _confirm() {
    // A camera animation only previews the choice. Gestures clear its target.
    final selected = _moveTo ?? _center;
    _stopMoving();
    Navigator.of(context).pop<LatLng>(selected);
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted || _tileError) return;
    setState(() => _tileError = true);
  }

  Widget _crosshair(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Semantics(
          container: true,
          label: strings.locationPickerCentreLabel,
          child: ExcludeSemantics(
            child: Container(
              key: const ValueKey<String>('location-picker-crosshair'),
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.palette.surface,
                border: Border.all(color: context.palette.outline),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: context.palette.shadow.withValues(alpha: 0.6),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                Icons.gps_fixed,
                size: 22,
                color: context.palette.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomPanel(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey<String>('location-picker-panel'),
      color: context.palette.surface,
      elevation: 8,
      shadowColor: context.palette.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(MeshbaseRadius.xl + 4),
        ),
        side: BorderSide(color: context.palette.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              MeshbaseSpace.xl,
              MeshbaseSpace.lg,
              MeshbaseSpace.xl,
              MeshbaseSpace.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.initialLocation == null
                      ? '${strings.locationRow} · ${strings.locationNotAdvertised}'
                      : strings.locationRow,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: context.palette.accent,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.xs),
                Text(
                  formatCoordinates(_center.latitude, _center.longitude),
                  key: const ValueKey<String>('location-picker-coordinates'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: MeshbaseSpace.lg),
                FilledButton.tonalIcon(
                  key: const ValueKey<String>('location-use-current'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _locating ? null : _useCurrentLocation,
                  icon: _locating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location, size: 18),
                  label: Text(strings.locationUseCurrentAction),
                ),
                const SizedBox(height: MeshbaseSpace.md),
                TextButton.icon(
                  key: const ValueKey<String>('location-enter-manually'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _enterManually,
                  icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                  label: Text(strings.locationEnterManuallyAction),
                ),
                const SizedBox(height: MeshbaseSpace.md),
                FilledButton(
                  key: const ValueKey<String>('location-set'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _confirm,
                  child: Text(
                    widget.areaPicker != null
                        ? strings.locationPickerUseThisCenter
                        : strings.locationSetAction,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(
          widget.areaPicker != null
              ? strings.locationPickerChooseMapCenter
              : strings.locationPickerTitle,
        ),
      ),
      body: LayoutBuilder(
        builder: (context, bounds) => Column(
          children: <Widget>[
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _center,
                      initialZoom: _zoom,
                      minZoom: kMapMinZoom,
                      maxZoom: kMapMaxZoom,
                      backgroundColor: context.palette.surface,
                      backgroundGridOptions: null,
                      onMapReady: _onMapReady,
                      onPositionChanged: _onPositionChanged,
                      onTap: _onMapTap,
                    ),
                    children: <Widget>[
                      buildMapTileLayer(
                        context,
                        tileProvider: _tileProvider,
                        onTileError: _onTileError,
                      ),
                      if (widget.areaPicker case final plan?)
                        PolygonLayer(
                          polygons: [
                            for (final tile in areaTiles(_center, plan: plan))
                              Polygon(
                                points: [
                                  tileCorner(tile.x, tile.y, plan.detail.zoom),
                                  tileCorner(
                                    tile.x + 1,
                                    tile.y,
                                    plan.detail.zoom,
                                  ),
                                  tileCorner(
                                    tile.x + 1,
                                    tile.y + 1,
                                    plan.detail.zoom,
                                  ),
                                  tileCorner(
                                    tile.x,
                                    tile.y + 1,
                                    plan.detail.zoom,
                                  ),
                                ],
                                color: context.palette.accent.withValues(
                                  alpha: 0.14,
                                ),
                                borderColor: context.palette.accent,
                                borderStrokeWidth: 1.5,
                              ),
                          ],
                        ),
                      buildMapAttribution(context),
                    ],
                  ),
                  if (_tileError)
                    Positioned(
                      top: MeshbaseSpace.md,
                      left: MeshbaseSpace.md,
                      right: MeshbaseSpace.md,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(MeshbaseRadius.md),
                        child: StatusBanner(
                          text: strings.mapTileError,
                          icon: Icons.cloud_off_outlined,
                          tone: BannerTone.warning,
                        ),
                      ),
                    ),
                  _crosshair(context),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: bounds.maxHeight * 0.55),
              child: _bottomPanel(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualLocationDialog extends StatefulWidget {
  const _ManualLocationDialog({required this.initial});

  final LatLng initial;

  @override
  State<_ManualLocationDialog> createState() => _ManualLocationDialogState();
}

class _ManualLocationDialogState extends State<_ManualLocationDialog> {
  late final TextEditingController _latitude = TextEditingController(
    text: widget.initial.latitude.toStringAsFixed(5),
  );
  late final TextEditingController _longitude = TextEditingController(
    text: widget.initial.longitude.toStringAsFixed(5),
  );
  String? _error;

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  void _submit() {
    final picked = parseCoordinates(_latitude.text, _longitude.text);
    if (picked == null) {
      setState(() {
        _error = '${strings.invalidValue}: ${strings.locationRangeHint}';
      });
      return;
    }
    Navigator.of(context).pop<LatLng>(picked);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    const coordinates = TextStyle(fontFamily: 'monospace');
    return AlertDialog(
      title: Text(strings.locationManualTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const ValueKey<String>('location-manual-latitude'),
              controller: _latitude,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              style: coordinates,
              decoration: InputDecoration(
                labelText: strings.latitudeLabel,
                helperText: strings.locationLatitudeHelper,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            TextField(
              key: const ValueKey<String>('location-manual-longitude'),
              controller: _longitude,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              style: coordinates,
              decoration: InputDecoration(
                labelText: strings.longitudeLabel,
                helperText: strings.locationLongitudeHelper,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: MeshbaseSpace.sm),
            Text(
              strings.locationCoordinatesHelper,
              style: theme.textTheme.bodySmall,
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: MeshbaseSpace.xs),
              Text(
                _error!,
                key: const ValueKey<String>('location-manual-error'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('location-manual-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancelAction),
        ),
        TextButton(
          key: const ValueKey<String>('location-manual-apply'),
          onPressed: _submit,
          child: Text(strings.locationManualApplyAction),
        ),
      ],
    );
  }
}
