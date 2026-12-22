import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/adaptive_title.dart';
import '../../app/widgets/main_tab_toolbar.dart';
import '../../app/widgets/manual_help.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/location/device_location.dart';
import '../../core/map_state.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../chats/thread_route.dart';
import '../contacts/contact_detail_page.dart';
import 'device_location_feedback.dart';
import 'field_drawing.dart';
import 'field_layers.dart';
import 'field_trace.dart';
import 'field_trail.dart';
import 'map_declutter.dart';
import 'map_filter_sheet.dart';
import 'map_filters.dart';
import 'map_markers.dart';
import 'map_search.dart';
import 'map_tiles.dart';
import 'offline_region.dart';
import 'raster_region.dart';
import 'region_page.dart';
import 'trail_page.dart';

/// The Maps destination: an OpenStreetMap base layer using Meshbase's dark
/// theme and the map's reported-location state.
class MapPage extends StatefulWidget {
  const MapPage({
    required this.model,
    this.controller,
    this.tileProvider,
    this.mapController,
    this.deviceLocation,
    this.now,
    this.initialMarkerId,
    this.messagePoint,
    this.region,
    this.openRegions,
    super.key,
  });

  /// Clock used for the phone-location age label. Defaults to [DateTime.now];
  /// tests inject a controllable clock.
  final DateTime Function()? now;

  final AppModel model;
  final RadioController? controller;

  /// Opens with this contact's marker card centred (for a pushed, focused map
  /// view). When the marker exists the saved camera state is not loaded or
  /// overwritten, so a scan result does not disturb the Map tab's last view.
  final String? initialMarkerId;

  /// Temporary chat pin, never persisted or sent to a radio.
  final LatLng? messagePoint;
  final OpenRegion? region;
  final Future<RegionLibrary> Function()? openRegions;

  /// Test seam: inject an offline tile provider so widget tests never touch
  /// the network or the cache plugin.
  final TileProvider? tileProvider;

  /// Test seam for programmatic map movements; the page owns one if omitted.
  final MapController? mapController;

  /// Phone-location seam. Production reads the phone's own position through
  /// `geolocator`; tests inject a fake so no plugin channel is used.
  final DeviceLocationService? deviceLocation;

  /// The production network provider with Meshbase's app-identifying
  /// User-Agent required by OpenStreetMap's tile policy.
  static NetworkTileProvider defaultTileProvider() => defaultMapTileProvider();

  @override
  State<MapPage> createState() => MapPageState();
}

class MapPageState extends State<MapPage> {
  late OpenRegion? _region = widget.region;
  bool _readingSource = false;
  bool _sourceFailed = false;
  TileProvider? _network;
  TileProvider get _tileProvider =>
      _network ??= widget.tileProvider ?? MapPage.defaultTileProvider();
  Future<RegionLibrary> Function() get _library =>
      widget.openRegions ?? RegionLibrary.open;

  final _ready = Completer<void>();
  late final Future<void> _restoring;

  Future<void> openFieldTool(
    FieldMapTool tool,
    bool Function() tabVisible,
  ) async {
    await _restoring;
    await _ready.future;
    if (!mounted || !tabVisible() || ModalRoute.isCurrentOf(context) != true)
      return;
    if (tool == FieldMapTool.offlineMaps) {
      await _manageMaps();
    } else {
      _openLayers(tool);
    }
  }

  void _openLayers([FieldMapTool? tool]) {
    final theme = Theme.of(context);
    final identity = widget.model.device?.publicKeyHex;
    final visibleLayers = _layerRadio == identity
        ? _layers
        : <FieldKind, List<FieldPin>>{};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FieldLayers(
        initialTool: tool,
        coverageBackdrop: () {
          if (_region case final region?) {
            return (
              layer: regionLayer(context, region.data),
              credit: SimpleAttributionLayer(
                backgroundColor: context.palette.surface,
                builder: (_) =>
                    Text(region.info.credit, style: theme.textTheme.labelSmall),
              ),
            );
          }
          if (_readingSource || _sourceFailed)
            return (
              layer: const SizedBox.shrink(),
              credit: const SizedBox.shrink(),
            );
          return (
            layer: buildMapTileLayer(
              context,
              tileProvider: defaultMapTileProvider(),
            ),
            credit: buildMapAttribution(context),
          );
        },
        events: widget.controller?.events,
        replay: (trace) {
          if (!mounted) return;
          setState(() {
            _replay = trace;
            _layerRadio = identity;
          });
        },
        camera: _mapController,
        model: widget.model,
        store: widget.controller?.store,
        drawings: _drawings,
        onDraw: (kind) {
          if (mounted) setState(() => _draft = FieldDrawing(kind, []));
        },
        onDrawings: (items) {
          if (mounted) setState(() => _drawings = items);
        },
        trail: _trail,
        onTrail: (item) {
          if (mounted) setState(() => _trail = item);
        },
        initial: visibleLayers,
        onUpdate: (layers) {
          if (mounted)
            setState(() {
              _layerRadio = identity;
              _layers = layers;
              if (!layers.containsKey(FieldKind.trace)) _replay = null;
            });
        },
      ),
    );
  }

  Future<void> _manageMaps() async {
    final result = await Navigator.push<OpenRegion>(
      context,
      MaterialPageRoute(
        builder: (_) => RegionPage(
          center: _mapController.camera.center,
          activeId: _region?.info.id ?? (_sourceFailed ? -1 : null),
          onLive: () => _showRegion(null),
          open: _library,
        ),
      ),
    );
    if (mounted && result != null) _showRegion(result);
  }

  Future<void> _restoreRegion() async {
    try {
      final library = await _library();
      final info = await library.active();
      if (info == null) {
        if (mounted) setState(() => _readingSource = false);
        return;
      }
      final data = await library.loadRegion(info.id);
      if (mounted)
        _showRegion(
          (info: info, data: data),
          focus: widget.initialMarkerId == null && widget.messagePoint == null,
        );
    } on Object {
      if (!mounted) return;
      setState(() {
        _readingSource = false;
        _sourceFailed = true;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(strings.mapCouldNotRestoreYourMapSelect)),
      );
    }
  }

  void _showRegion(OpenRegion? next, {bool focus = true}) {
    if (!mounted) return;
    setState(() {
      _readingSource = _sourceFailed = false;
      _region = next;
      _pendingRestoredCamera = null;
      if (next != null) _network = null;
      _tileError = _hasPendingTile = false;
      _pendingTileKeys.clear();
    });
    if (next == null || !focus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _region != next || !_mapReady) return;
      final points = next.data.points;
      if (points.length == 1) {
        _mapController.move(
          points.first,
          next.data is RasterRegion
              ? (next.data as RasterRegion).initialZoom
              : 14,
        );
        return;
      }
      _mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.all(56),
          maxZoom: 16,
        ),
      );
    });
  }

  late final DeviceLocationService _deviceLocation =
      widget.deviceLocation ?? const GeolocatorDeviceLocationService();
  late final MapController _mapController =
      widget.mapController ?? MapController();
  late final bool _ownsMapController = widget.mapController == null;
  final StreamController<void> _tileReset = StreamController<void>.broadcast();
  Map<FieldKind, List<FieldPin>> _layers = {};
  FieldTrace? _replay;
  FieldDrawing? _draft;
  List<FieldDrawing> _drawings = [];
  TrailSelection? _trail;
  String? _layerRadio;
  bool _tileError = false;
  bool _hasPendingTile = false;
  bool _stateLoadFailed = false;
  String? _selectedMarkerId;
  MapFilters _filters = const MapFilters();
  Timer? _saveTimer;
  SavedMapState? _pendingSave;
  SavedMapState? _pendingRestoredCamera;
  bool _restored = false;
  bool _mapReady = false;
  bool _applyingRestore = false;
  bool _searchOpen = false;
  bool _locatingPhone = false;
  ({LatLng point, DateTime capturedAt})? _phoneLocation;
  int _phoneLocationGeneration = 0;
  Timer? _phoneLocationAgeTimer;
  late final WidgetsBindingObserver _lifecycleObserver;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late final LatLng _initialCenter;
  late final double _initialZoom;
  late final CameraFit? _initialCameraFit;
  late double _zoomBucket;
  late bool _showNodeLabels;

  @override
  void initState() {
    super.initState();
    final initial = mapMarkersFromModel(widget.model);
    MapMarker? focused;
    if (widget.initialMarkerId != null) {
      _selectedMarkerId = widget.initialMarkerId;
      for (final marker in initial) {
        if (marker.id == widget.initialMarkerId) {
          focused = marker;
          break;
        }
      }
    }
    if (widget.messagePoint case final point?) {
      _initialCenter = point;
      _initialZoom = kMapCentredZoom;
      _initialCameraFit = null;
    } else if (_region case final region?) {
      final points = region.data.points;
      _initialCenter = points.first;
      _initialZoom = region.data is RasterRegion
          ? (region.data as RasterRegion).initialZoom
          : 14;
      _initialCameraFit = points.length == 1
          ? null
          : CameraFit.coordinates(
              coordinates: points,
              padding: const EdgeInsets.all(56),
              maxZoom: 16,
            );
    } else if (focused != null) {
      _initialCenter = focused.point;
      _initialZoom = 14;
      _initialCameraFit = null;
    } else if (initial.isEmpty) {
      _initialCenter = const LatLng(0, 0);
      _initialZoom = 2;
      _initialCameraFit = null;
    } else if (initial.length == 1) {
      _initialCenter = initial.single.point;
      _initialZoom = 12;
      _initialCameraFit = null;
    } else {
      _initialCenter = initial.first.point;
      _initialZoom = 2;
      _initialCameraFit = CameraFit.coordinates(
        coordinates: <LatLng>[for (final marker in initial) marker.point],
        padding: const EdgeInsets.all(72),
        maxZoom: 16,
      );
    }
    _zoomBucket = mapZoomBucket(_initialZoom);
    _showNodeLabels = mapLabelsVisibleAtZoom(_initialZoom);
    _lifecycleObserver = _MapLifecycleObserver(
      onHidden: _clearPhoneLocation,
      onResumed: _repaintAfterResume,
    );
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
    final restoring = <Future<void>>[];
    // A focused view starts from the marker, not the Map tab's saved camera
    // and filters. Leaving [_restored] false also stops it saving its camera.
    if (_region == null &&
        (widget.tileProvider == null || widget.openRegions != null)) {
      _readingSource = true;
      restoring.add(_restoreRegion());
    }
    if (_region == null && focused == null && widget.messagePoint == null)
      restoring.add(_loadMapState());
    _restoring = Future.wait(restoring).then((_) {});
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _phoneLocationAgeTimer?.cancel();
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    unawaited(_flushSave());
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (_ownsMapController) _mapController.dispose();
    unawaited(_tileReset.close());
    super.dispose();
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted || _region != null || _tileError) return;
    setState(() => _tileError = true);
  }

  /// Marks the loading indicator while at least one visible tile is pending.
  ///
  /// Each tile's [TileLayer.tileBuilder] reports on every build: a pending
  /// square adds itself to [_pendingTileKeys]; once its image resolves it is
  /// removed, and [_hasPendingTile] stays true until the last one finishes.
  final Set<TileCoordinates> _pendingTileKeys = <TileCoordinates>{};
  bool _tileReportScheduled = false;

  void _onTilePending(TileImage tile) {
    if (_region != null) return;
    if (tile.loadError ||
        tile.imageInfo != null ||
        tile.loadFinishedAt != null) {
      // Loaded or failed: flutter_map no longer draws this tile as pending.
      _pendingTileKeys.remove(tile.coordinates);
    } else {
      _pendingTileKeys.add(tile.coordinates);
    }
    // Reports arrive during build, so apply the pending state after the frame.
    if (_tileReportScheduled) return;
    _tileReportScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tileReportScheduled = false;
      if (!mounted) return;
      final pending = _pendingTileKeys.isNotEmpty;
      if (!pending) _pendingTileKeys.clear();
      if (pending != _hasPendingTile) {
        setState(() => _hasPendingTile = pending);
      }
    });
  }

  void _retryTiles() {
    if (!mounted) return;
    setState(() {
      _tileError = false;
      _pendingTileKeys.clear();
      _hasPendingTile = false;
    });
    _tileReset.add(null);
  }

  List<MapMarker> _visibleMarkers() {
    return filterMapMarkers(
      widget.model,
      mapMarkersFromModel(widget.model),
      visibleKinds: _filters.visibleKinds,
      maxAgeHours: _filters.maxAgeHours,
      keyPrefixEnabled: _filters.keyPrefixEnabled,
      keyPrefix: _filters.keyPrefix,
    );
  }

  MapDeclutterResult _declutterMarkers(List<MapMarker> markers) {
    return declutterMapMarkers(
      markers,
      bucketZoom: _zoomBucket,
      showLabels: _showNodeLabels,
      pathHashByteWidth: mapPathHashByteWidth(
        widget.model.device?.pathHashMode,
      ),
      selectedMarkerId: _selectedMarkerId,
    );
  }

  void _setFilters(MapFilters filters) {
    setState(() {
      _filters = filters;
      _selectedMarkerId = null;
    });
    _queueMapSave(_mapController.camera);
  }

  void _clearFilters() => _setFilters(const MapFilters());

  Future<void> _loadMapState() async {
    SavedMapState? saved;
    var loadFailed = false;
    try {
      saved = await widget.controller?.loadMapState();
    } on Object {
      // A store failure must not take the map down with an uncaught error;
      // the map just opens on its defaults and says so.
      loadFailed = true;
    }
    if (!mounted) {
      _restored = true;
      return;
    }
    if (loadFailed) setState(() => _stateLoadFailed = true);
    if (saved != null) {
      final filters = mapFiltersFromSaved(saved);
      setState(() {
        _filters = filters;
        _selectedMarkerId = null;
      });
      if (_region == null) _pendingRestoredCamera = saved;
      _applyPendingRestoredCamera();
    }
    _restored = true;
  }

  void _applyPendingRestoredCamera() {
    final saved = _pendingRestoredCamera;
    if (saved == null || !_mapReady) return;
    _pendingRestoredCamera = null;
    _applyingRestore = true;
    _mapController.move(LatLng(saved.lat, saved.lon), saved.zoom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _applyingRestore = false;
    });
  }

  void _onMapReady() {
    _mapReady = true;
    if (!_ready.isCompleted) _ready.complete();
    _syncDeclutterZoom(_mapController.camera.zoom);
    _applyPendingRestoredCamera();
  }

  void _syncDeclutterZoom(double zoom) {
    final bucket = mapZoomBucket(zoom);
    final showLabels = mapLabelsVisibleAtZoom(zoom);
    if (bucket == _zoomBucket && showLabels == _showNodeLabels) return;
    if (!mounted) return;
    setState(() {
      _zoomBucket = bucket;
      _showNodeLabels = showLabels;
    });
  }

  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    _syncDeclutterZoom(camera.zoom);
    if (!_restored || _applyingRestore) return;
    _queueMapSave(camera);
  }

  void _queueMapSave(MapCamera camera) {
    if (!_restored) return;
    _pendingSave = SavedMapState(
      lat: camera.center.latitude,
      lon: camera.center.longitude,
      zoom: camera.zoom,
      visibleKinds: <String>{
        for (final kind in _filters.visibleKinds) kind.name,
      },
      maxAgeHours: _filters.maxAgeHours,
      keyPrefixEnabled: _filters.keyPrefixEnabled,
      keyPrefix: _filters.keyPrefix,
    );
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_flushSave());
    });
  }

  Future<void> _flushSave() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final pending = _pendingSave;
    _pendingSave = null;
    if (pending == null) return;
    try {
      await widget.controller?.saveMapState(pending);
    } on Object {
      // Losing a debounced map-state save is not fatal; the next move retries.
    }
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) _searchController.clear();
    });
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocusNode.requestFocus();
      });
    } else {
      _searchFocusNode.unfocus();
    }
  }

  void _closeSearch() {
    setState(() {
      _searchOpen = false;
      _searchController.clear();
    });
    _searchFocusNode.unfocus();
  }

  void _selectSearchResult(ContactView contact, MapMarker marker) {
    setState(() {
      _selectedMarkerId = marker.id;
      _searchOpen = false;
      _searchController.clear();
    });
    _searchFocusNode.unfocus();
    _centerOn(marker);
  }

  Future<void> _showFilterSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) =>
          MapFilterSheet(initial: _filters, onChanged: _setFilters),
    );
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final zoom = (camera.zoom + delta)
        .clamp(kMapMinZoom, kMapMaxZoom)
        .toDouble();
    _mapController.move(camera.center, zoom);
  }

  void _fitVisibleMarkers() {
    final markers = _visibleMarkers();
    if (markers.isEmpty) {
      _mapController.move(const LatLng(0, 0), kMapMinZoom);
      return;
    }
    if (markers.length == 1) {
      _mapController.move(markers.single.point, 12);
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: <LatLng>[for (final marker in markers) marker.point],
        padding: const EdgeInsets.all(72),
        maxZoom: 16,
      ),
    );
  }

  MapMarker? _selfMarker(Iterable<MapMarker> markers) {
    for (final marker in markers) {
      if (marker.isSelf) return marker;
    }
    return null;
  }

  void _centerOnSelf(MapMarker self) {
    _mapController.move(
      self.point,
      math.max(_mapController.camera.zoom, kMapCentredZoom),
    );
  }

  /// Asks the phone for its own position. The radio's advertised location is a
  /// different thing and is never changed from the Map tab.
  Future<void> _goToMyLocation() async {
    final generation = ++_phoneLocationGeneration;
    setState(() => _locatingPhone = true);
    final result = await _deviceLocation.current();
    if (!mounted || generation != _phoneLocationGeneration) return;
    setState(() => _locatingPhone = false);
    switch (result) {
      case DeviceLocationFix(:final lat, :final lon):
        final point = LatLng(lat, lon);
        setState(() => _phoneLocation = (point: point, capturedAt: _now()));
        _armPhoneLocationAgeTimer();
        // Keep a closer zoom the user already chose; otherwise use the same
        // street-level zoom as the Map tab's other "center on a node" action.
        _mapController.move(
          point,
          math.max(_mapController.camera.zoom, kMapCentredZoom),
        );
      case DeviceLocationPermissionDenied():
      case DeviceLocationServiceDisabled():
      case DeviceLocationUnavailable():
        showDeviceLocationFailure(context, result, _deviceLocation);
    }
  }

  /// Keeps the marker's age current while the map is visible.
  void _armPhoneLocationAgeTimer() {
    _phoneLocationAgeTimer?.cancel();
    _phoneLocationAgeTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && _phoneLocation != null) {
        setState(() {});
      }
    });
  }

  /// A phone fix is only shown while the app is in front; backgrounding the
  /// app drops it and invalidates a call still in flight.
  void _clearPhoneLocation() {
    _phoneLocationGeneration++;
    _phoneLocationAgeTimer?.cancel();
    _phoneLocationAgeTimer = null;
    if (!mounted || (_phoneLocation == null && !_locatingPhone)) return;
    setState(() {
      _phoneLocation = null;
      _locatingPhone = false;
    });
  }

  /// Frames are suppressed while paused; when the app resumes after a clear
  /// the map is repainted so the dropped phone marker disappears.
  void _repaintAfterResume() {
    if (!mounted) return;
    setState(() {});
  }

  DateTime _now() => (widget.now ?? DateTime.now)();

  String _phoneLocationLabel(DateTime capturedAt) =>
      strings.mapPhoneLocationAge(_mapPhoneAge(capturedAt, _now()));

  Color _markerColor(MapMarkerKind kind) => switch (kind) {
    MapMarkerKind.self => context.palette.surface,
    MapMarkerKind.chat => context.palette.mapChat,
    MapMarkerKind.repeater => context.palette.mapRepeater,
    MapMarkerKind.roomServer => context.palette.mapRoomServer,
    MapMarkerKind.sensor => context.palette.mapSensor,
    MapMarkerKind.unknown => context.palette.surfaceRaised,
  };

  IconData _markerIcon(MapMarkerKind kind) => switch (kind) {
    MapMarkerKind.self => Icons.person_pin_circle,
    MapMarkerKind.chat => Icons.person,
    MapMarkerKind.repeater => Icons.router,
    MapMarkerKind.roomServer => Icons.meeting_room,
    MapMarkerKind.sensor => Icons.sensors,
    MapMarkerKind.unknown => Icons.device_unknown,
  };

  Marker _buildMarker(
    MapMarker marker, {
    String? overlapPrefix,
    bool selected = false,
  }) {
    final borderColor = overlapPrefix != null
        ? context.palette.warning
        : selected
        ? context.palette.accent
        : context.palette.textPrimary;
    return Marker(
      point: marker.point,
      width: MeshbaseTarget.minSize,
      height: MeshbaseTarget.minSize,
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        label: marker.semanticsLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectMarker(marker.id),
          child: ExcludeSemantics(
            child: Center(
              child: Container(
                key: ValueKey<String>('map-marker-${marker.id}'),
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _markerColor(marker.kind),
                  border: Border.all(
                    color: borderColor,
                    width: overlapPrefix != null ? 3.5 : 2.5,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: context.palette.shadow.withValues(alpha: 0.7),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(
                  _markerIcon(marker.kind),
                  color: marker.isSelf
                      ? context.palette.accent
                      : context.palette.textPrimary,
                  size: 19,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Marker _buildPhoneLocationMarker(
    LatLng point,
    DateTime capturedAt,
    String label,
  ) {
    return Marker(
      point: point,
      width: 160,
      height: 48,
      child: Semantics(
        container: true,
        label: label,
        child: ExcludeSemantics(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  key: const ValueKey<String>('map-phone-location-marker'),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.palette.accent,
                    border: Border.all(
                      color: context.palette.textPrimary,
                      width: 2.5,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: context.palette.shadow.withValues(alpha: 0.7),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  key: const ValueKey<String>('map-phone-location-age'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(MeshbaseRadius.sm),
                    border: Border.all(color: context.palette.outline),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Marker _buildClusterMarker(MapCluster cluster) {
    final count = cluster.count;
    final colliding = cluster.hasOverlapCollision;
    return Marker(
      point: cluster.point,
      width: kMapClusterTargetSize,
      height: kMapClusterTargetSize,
      child: Semantics(
        container: true,
        button: true,
        label: strings.mapClusterSemantics(count),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _zoomToCluster(cluster),
          child: ExcludeSemantics(
            child: Center(
              child: Container(
                key: ValueKey<String>('map-cluster-${cluster.cellKey}'),
                width: kMapClusterCirclePx,
                height: kMapClusterCirclePx,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.palette.accentContainer,
                  border: Border.all(
                    color: colliding
                        ? context.palette.warning
                        : context.palette.onAccentContainer,
                    width: colliding ? 3.0 : 2.5,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: context.palette.shadow.withValues(alpha: 0.7),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$count',
                            maxLines: 1,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: context.palette.onAccentContainer,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ),
                    ),
                    if (colliding)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: _collisionBadge(
                          ValueKey<String>(
                            'map-collision-cluster-${cluster.cellKey}',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Marker _buildStackMarker(MapOverlapStack stack) {
    final count = stack.count;
    final selected = stack.isSelected;
    final colliding = stack.hasOverlapCollision;
    final selfStack = stack.containsSelf;
    return Marker(
      point: stack.point,
      width: kMapStackHitboxPx,
      height: kMapStackHitboxPx,
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        label: strings.mapStackSemantics(count),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showOverlapStackSheet(stack),
          child: ExcludeSemantics(
            child: Container(
              key: ValueKey<String>('map-stack-${stack.key}'),
              width: kMapStackHitboxPx - 2,
              height: kMapStackHitboxPx - 2,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: context.palette.warningContainer,
                borderRadius: BorderRadius.circular(MeshbaseRadius.md),
                border: Border.all(
                  color: selected
                      ? context.palette.accent
                      : context.palette.warning,
                  width: selected ? 3.0 : 2.5,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: context.palette.shadow.withValues(alpha: 0.7),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            selfStack
                                ? Icons.person_pin_circle
                                : Icons.layers_outlined,
                            size: 15,
                            color: selfStack
                                ? context.palette.accent
                                : context.palette.warning,
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$count',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: context.palette.textPrimary,
                                    fontWeight: FontWeight.w800,
                                    height: 1.0,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (colliding)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: _collisionBadge(
                        ValueKey<String>('map-collision-stack-${stack.key}'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _collisionBadge(Key key) {
    return Container(
      key: key,
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.palette.danger,
        border: Border.all(color: context.palette.surface, width: 1.5),
      ),
      child: Icon(
        Icons.warning_amber_rounded,
        size: 11,
        color: context.palette.onDanger,
      ),
    );
  }

  Marker _buildLabelMarker(MapMarkerLabel label) {
    final marker = label.marker;
    final theme = Theme.of(context);
    return Marker(
      point: marker.point,
      width: 140,
      height: 26,
      alignment: Alignment.topCenter,
      child: IgnorePointer(
        key: ValueKey<String>('map-label-${marker.id}'),
        child: Transform.translate(
          offset: const Offset(0, -20),
          child: ExcludeSemantics(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: label.isOverlap
                      ? context.palette.warningContainer
                      : context.palette.surface,
                  borderRadius: BorderRadius.circular(MeshbaseRadius.sm),
                  border: Border.all(
                    color: label.isOverlap
                        ? context.palette.warning
                        : context.palette.outline,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: context.palette.shadow.withValues(alpha: 0.5),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  label.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    height: 1.15,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Fits a cluster's member bounds with the reference `_zoomToCluster`
  /// semantics: 72px padding and a 16 zoom ceiling.
  void _zoomToCluster(MapCluster cluster) {
    var minLat = double.infinity;
    var maxLat = -double.infinity;
    var minLon = double.infinity;
    var maxLon = -double.infinity;
    for (final marker in cluster.members) {
      minLat = math.min(minLat, marker.point.latitude);
      maxLat = math.max(maxLat, marker.point.latitude);
      minLon = math.min(minLon, marker.point.longitude);
      maxLon = math.max(maxLon, marker.point.longitude);
    }
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds(LatLng(minLat, minLon), LatLng(maxLat, maxLon)),
        padding: const EdgeInsets.all(72),
        maxZoom: 16,
      ),
    );
  }

  /// Returns the live member list that should replace an open chooser snapshot.
  ///
  /// If a current stack still contains two or more of the original members its
  /// whole member list is kept (including any newly joined members). Otherwise
  /// every surviving original member is listed, even when a dissolved stack is
  /// now several separate individual markers, in original member order.
  /// Removed or filtered-out members are absent, so stale ids cannot be chosen.
  List<MapMarker> _liveChooserMembers(
    MapDeclutterResult live,
    List<String> originalMemberIds,
  ) {
    final originalIds = originalMemberIds.toSet();
    MapOverlapStack? bestStack;
    var bestOverlap = 0;
    for (final stack in live.stacks) {
      final overlap = stack.members
          .where((MapMarker marker) => originalIds.contains(marker.id))
          .length;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        bestStack = stack;
      }
    }
    if (bestStack != null && bestOverlap >= 2) return bestStack.members;
    final survivorsById = <String, MapMarker>{};
    for (final item in live.items) {
      for (final marker in item.members) {
        if (originalIds.contains(marker.id)) survivorsById[marker.id] = marker;
      }
    }
    return <MapMarker>[
      for (final id in originalMemberIds)
        if (survivorsById[id] != null) survivorsById[id]!,
    ];
  }

  /// The contact behind a plotted marker. The overlap chooser lists markers
  /// keyed by label as well as markers keyed by contact id (the radio's self
  /// marker has no contact), so fall back to the unique public key, then to
  /// the unique contact with the same label at the same reported position.
  ContactView? _contactForMarker(MapMarker? marker) {
    if (marker == null || marker.isSelf) return null;
    if (widget.model.contactById(marker.id) != null) {
      return widget.model.contactById(marker.id);
    }
    if (marker.publicKeyHex.isNotEmpty) {
      final byKey = widget.model.contactByPublicKey(marker.publicKeyHex);
      if (byKey != null) return byKey;
    }
    ContactView? match;
    for (final contact in widget.model.contacts) {
      if ((contact.name == marker.label ||
              contact.displayName == marker.label) &&
          contact.latE6 == (marker.point.latitude * 1e6).round() &&
          contact.lonE6 == (marker.point.longitude * 1e6).round()) {
        if (match != null) return null;
        match = contact;
      }
    }
    return match;
  }

  Widget _buildStackMemberRow(
    BuildContext sheetContext,
    MapMarker marker,
    ContactView? contact,
  ) {
    final title = marker.isSelf ? strings.mapSelfLabel : marker.label;
    final rawType = !marker.isSelf && contact != null
        ? contact.typeLabel
        : marker.kindLabel;
    final typeLabel = rawType == title ? '' : rawType;
    final extras = <String>[
      if (marker.isSelf &&
          marker.label.trim().isNotEmpty &&
          marker.label.trim() != title.trim())
        marker.label.trim(),
      if (contact?.lastAdvert != null) formatAge(contact!.lastAdvert!),
      if (contact != null) contact.routeLabel,
    ];
    final style = Theme.of(sheetContext).textTheme.bodySmall;
    return ListTile(
      key: ValueKey<String>('map-stack-member-${marker.id}'),
      dense: true,
      leading: Icon(
        _markerIcon(marker.kind),
        color: marker.isSelf
            ? context.palette.accent
            : _markerColor(marker.kind),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      // A single ellipsized line keeps the row bounded at large text scales
      // on narrow screens instead of overflowing the trailing separators.
      subtitle: Text(
        <String>[if (typeLabel.isNotEmpty) typeLabel, ...extras].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
      onTap: () => Navigator.of(sheetContext).pop(marker.id),
    );
  }

  /// Opens Meshbase's spatial overlap chooser. It rebuilds from the live
  /// filtered markers while open, so removed or filtered-out members cannot be
  /// selected and moved members are shown from their current marker.
  Future<void> _showOverlapStackSheet(MapOverlapStack stack) async {
    final originalMemberIds = <String>[
      for (final marker in stack.members) marker.id,
    ];
    final selectedId = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.palette.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return ListenableBuilder(
          listenable: widget.model,
          builder: (BuildContext context, Widget? _) {
            final live = _declutterMarkers(_visibleMarkers());
            final members = _liveChooserMembers(live, originalMemberIds);
            final theme = Theme.of(context);
            return SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        MeshbaseSpace.xl,
                        0,
                        MeshbaseSpace.xl,
                        MeshbaseSpace.xs,
                      ),
                      child: Text(
                        members.isEmpty
                            ? strings.mapStackChooserEmpty
                            : strings.mapStackChooserTitle(members.length),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (members.isNotEmpty) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          MeshbaseSpace.xl,
                          0,
                          MeshbaseSpace.xl,
                          MeshbaseSpace.sm,
                        ),
                        child: Text(
                          strings.mapStackChooserHint,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.palette.textSecondary,
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight:
                              MediaQuery.sizeOf(sheetContext).height * 0.5,
                        ),
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(
                            bottom: MeshbaseSpace.md,
                          ),
                          children: <Widget>[
                            for (final marker in members)
                              _buildStackMemberRow(
                                sheetContext,
                                marker,
                                _contactForMarker(marker),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (selectedId == null || !mounted) return;
    final stillVisible = _visibleMarkers().any(
      (MapMarker marker) => marker.id == selectedId,
    );
    if (!stillVisible) return;
    _selectMarker(selectedId);
  }

  void _selectMarker(String id) {
    setState(() => _selectedMarkerId = id);
  }

  void _closeCard() {
    setState(() => _selectedMarkerId = null);
  }

  void _centerOn(MapMarker marker) {
    final zoom = math.max(_mapController.camera.zoom, kMapCentredZoom);
    _mapController.move(marker.point, zoom);
  }

  Future<void> _copyCoordinates(BuildContext context, MapMarker marker) async {
    await Clipboard.setData(
      ClipboardData(text: formatMapCoordinates(marker.point)),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.copiedToClipboard)));
  }

  void _openChat(BuildContext context, ContactView contact) {
    final threadKey =
        contact.type == ContactType.repeater ||
            contact.type == ContactType.sensor
        ? 'cli:${contact.id}'
        : contact.key;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ThreadRoute(
          model: widget.model,
          threadKey: threadKey,
          controller: widget.controller,
        ),
      ),
    );
  }

  void _openDetails(BuildContext context, ContactView contact) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ContactDetailPage(
          model: widget.model,
          contactId: contact.id,
          controller: widget.controller,
        ),
      ),
    );
  }

  Widget _buildMarkerCard(
    BuildContext context,
    MapMarker marker,
    ContactView? contact,
  ) {
    final theme = Theme.of(context);
    final isSelf = marker.isSelf;
    return Material(
      key: const ValueKey<String>('map-marker-card'),
      color: context.palette.surface,
      elevation: 8,
      shadowColor: context.palette.shadow,
      borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          MeshbaseSpace.md,
          MeshbaseSpace.sm,
          MeshbaseSpace.sm,
          MeshbaseSpace.xs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _markerColor(marker.kind),
                    border: Border.all(
                      color: context.palette.textPrimary,
                      width: 2.5,
                    ),
                  ),
                  child: Icon(
                    _markerIcon(marker.kind),
                    color: isSelf
                        ? context.palette.accent
                        : context.palette.textPrimary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: MeshbaseSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(marker.label, style: theme.textTheme.titleSmall),
                      Text(
                        marker.kindLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: strings.closeAction,
                  onPressed: _closeCard,
                ),
              ],
            ),
            const SizedBox(height: MeshbaseSpace.xs),
            Padding(
              padding: const EdgeInsets.only(right: MeshbaseSpace.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _MapInfoLine(
                    label: strings.positionLabel,
                    value: formatMapCoordinates(marker.point),
                  ),
                  if (!isSelf) ...<Widget>[
                    _MapInfoLine(
                      label: strings.lastHeardLabel,
                      value: contact?.lastAdvert == null
                          ? '—'
                          : formatAge(contact!.lastAdvert!),
                    ),
                    _MapInfoLine(
                      label: strings.connectionLabel,
                      value: contact?.pathLabel ?? '—',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: MeshbaseSpace.lg),
            if (!isSelf && contact != null) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openChat(context, contact),
                      icon: const Icon(Icons.chat_bubble_outline, size: 18),
                      label: Text(strings.mapOpenChatAction),
                    ),
                  ),
                  const SizedBox(width: MeshbaseSpace.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openDetails(context, contact),
                      icon: const Icon(Icons.info_outline, size: 18),
                      label: Text(strings.contactDetailsSection),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.md),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: MeshbaseSpace.md,
              children: <Widget>[
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => _centerOn(marker),
                    icon: const Icon(Icons.my_location, size: 18),
                    label: Text(strings.mapCenterAction),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => _copyCoordinates(context, marker),
                    icon: const Icon(Icons.copy, size: 18),
                    label: Text(strings.copyAction),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A compact row of applied filters above the legend. Each chip has its
  /// own remove action; the bar disappears when no condition is applied.
  Widget _buildAppliedFilterBar(BuildContext context, double top) {
    final chips = _filters.appliedFilters;
    if (chips.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Positioned(
      top: top,
      left: MeshbaseSpace.md,
      right: MeshbaseSpace.md,
      child: Material(
        key: const ValueKey<String>('map-applied-filters'),
        color: context.palette.surface,
        elevation: 4,
        shadowColor: context.palette.shadow,
        borderRadius: BorderRadius.circular(MeshbaseRadius.md),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MeshbaseSpace.sm,
            vertical: MeshbaseSpace.xs,
          ),
          child: Wrap(
            spacing: MeshbaseSpace.xs,
            runSpacing: MeshbaseSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                strings.mapAppliedFiltersLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.textSecondary,
                ),
              ),
              for (final chip in chips)
                InputChip(
                  key: ValueKey<String>('map-applied-filter-${chip.id}'),
                  label: Text(chip.label, maxLines: 1),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onDeleted: () => _setFilters(chip.remove(_filters)),
                  deleteIcon: const Icon(Icons.close, size: 16),
                  tooltip: strings.mapFilterRemoveSemantics(chip.label),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegend(
    BuildContext context,
    List<MapMarker> visibleMarkers,
    double top,
  ) {
    final theme = Theme.of(context);
    final counts = <MapMarkerKind, int>{};
    for (final marker in visibleMarkers) {
      counts.update(marker.kind, (int count) => count + 1, ifAbsent: () => 1);
    }
    final selfCount = counts[MapMarkerKind.self] ?? 0;
    final contactCount = visibleMarkers.length - selfCount;
    return Positioned.fill(
      top: top,
      left: MeshbaseSpace.md,
      right: MeshbaseSpace.md + MeshbaseTarget.minSize * 2 + MeshbaseSpace.sm,
      bottom: MediaQuery.sizeOf(context).height * 0.6,
      child: IgnorePointer(
        child: Scrollbar(
          child: SingleChildScrollView(
            key: const ValueKey<String>('map-legend-scroll'),
            child: Material(
              color: context.palette.surface,
              elevation: 4,
              shadowColor: context.palette.shadow,
              borderRadius: BorderRadius.circular(MeshbaseRadius.md),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MeshbaseSpace.sm,
                  vertical: MeshbaseSpace.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Wrap(
                      spacing: MeshbaseSpace.xs,
                      runSpacing: MeshbaseSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.layers_outlined,
                          size: 16,
                          color: context.palette.accent,
                        ),
                        MergeSemantics(
                          child: Text(
                            strings.mapVisibleCount(visibleMarkers.length),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${strings.contactCount(contactCount)} · '
                          '${strings.mapSelfCount(selfCount)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (counts.isNotEmpty) ...<Widget>[
                      const SizedBox(height: MeshbaseSpace.xs),
                      Wrap(
                        spacing: MeshbaseSpace.md,
                        runSpacing: 2,
                        children: <Widget>[
                          for (final kind in kMapLegendOrder)
                            if ((counts[kind] ?? 0) > 0)
                              Semantics(
                                label:
                                    '${mapMarkerKindLabel(kind)}: ${counts[kind]}',
                                child: ExcludeSemantics(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        _markerIcon(kind),
                                        size: 14,
                                        color: kind == MapMarkerKind.self
                                            ? context.palette.accent
                                            : _markerColor(kind),
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '${mapMarkerKindLabel(kind)} '
                                          '${counts[kind]}',
                                          softWrap: true,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterButton(BuildContext context, double top) {
    final activeCount = _filters.activeCount;
    return Positioned(
      top: top,
      right: MeshbaseSpace.md,
      child: _MapControlButton(
        buttonKey: const ValueKey<String>('map-filter-button'),
        tooltip: strings.mapFiltersTooltip,
        onPressed: () => _showFilterSheet(context),
        active: activeCount > 0,
        icon: Badge.count(
          count: activeCount,
          isLabelVisible: activeCount > 0,
          child: const Icon(Icons.filter_list),
        ),
      ),
    );
  }

  Widget _buildTileErrorStrip() {
    return Positioned(
      top: MeshbaseSpace.md,
      left: MeshbaseSpace.md,
      right: MeshbaseSpace.md,
      child: Row(
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              key: const ValueKey<String>('map-tile-error'),
              borderRadius: BorderRadius.circular(MeshbaseRadius.md),
              child: StatusBanner(
                text: strings.mapTileError,
                icon: Icons.cloud_off_outlined,
                tone: BannerTone.warning,
                action: TextButton(
                  onPressed: _retryTiles,
                  child: Text(strings.mapRetryAction),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTileLoadingIndicator() {
    final theme = Theme.of(context);
    return Positioned(
      top: MeshbaseSpace.md,
      left: MeshbaseSpace.md,
      right: MeshbaseSpace.md,
      child: IgnorePointer(
        child: Center(
          child: Semantics(
            key: const ValueKey<String>('map-tile-loading'),
            liveRegion: true,
            label: strings.mapTileLoading,
            child: Material(
              color: context.palette.surface,
              elevation: 4,
              shadowColor: context.palette.shadow,
              borderRadius: BorderRadius.circular(MeshbaseRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MeshbaseSpace.sm,
                  vertical: MeshbaseSpace.xs,
                ),
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.map_outlined,
                        size: 14,
                        color: context.palette.accent,
                      ),
                      const SizedBox(width: MeshbaseSpace.xs),
                      Flexible(
                        child: Text(
                          strings.mapTileLoading,
                          style: theme.textTheme.bodySmall,
                        ),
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

  Widget _buildSearchButton(BuildContext context, double top) {
    return Positioned(
      top: top,
      right: 64,
      child: _MapControlButton(
        buttonKey: const ValueKey<String>('map-search-button'),
        tooltip: strings.mapSearchTooltip,
        onPressed: _toggleSearch,
        active: _searchOpen,
        icon: const Icon(Icons.search),
      ),
    );
  }

  Widget _buildSearchPanel(
    BuildContext context,
    List<MapMarker> visibleMarkers,
    double top,
  ) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim();
    final matches = query.isEmpty
        ? const <MapSearchMatch>[]
        : searchMapContacts(widget.model, query);
    final visible = <String, MapMarker>{
      for (final marker in visibleMarkers)
        if (!marker.isSelf) marker.id: marker,
    };
    return Positioned(
      top: top + 76,
      left: MeshbaseSpace.md,
      right: MeshbaseSpace.md,
      child: Material(
        color: context.palette.surface,
        elevation: 8,
        shadowColor: context.palette.shadow,
        borderRadius: BorderRadius.circular(MeshbaseRadius.md),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const ValueKey<String>('map-search-field'),
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: strings.mapSearchHint,
                        isDense: true,
                        prefixIcon: const Icon(Icons.search, size: 20),
                        border: InputBorder.none,
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                key: const ValueKey<String>('map-search-clear'),
                                tooltip: strings.closeAction,
                                icon: const Icon(Icons.backspace_outlined),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                              ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey<String>('map-search-close'),
                    tooltip: strings.closeAction,
                    icon: const Icon(Icons.close),
                    onPressed: _closeSearch,
                  ),
                ],
              ),
            ),
            if (query.isNotEmpty) ...<Widget>[
              Divider(height: 1, color: context.palette.outline),
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(MeshbaseSpace.md),
                  child: Text(
                    strings.mapSearchNoResults,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: <Widget>[
                      for (final match in matches)
                        _buildSearchResultRow(match, visible[match.contact.id]),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResultRow(MapSearchMatch match, MapMarker? marker) {
    final contact = match.contact;
    final kind = mapMarkerKindForContact(contact.type);
    final enabled = marker != null;
    final subtitle = !match.hasReportedLocation
        ? strings.mapSearchNoLocation
        : !enabled
        ? strings.mapSearchHiddenByFilters
        : '${contact.typeLabel} · ${formatMapCoordinates(marker.point)}';
    return InkWell(
      key: ValueKey<String>('map-search-result-${contact.id}'),
      onTap: enabled ? () => _selectSearchResult(contact, marker) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MeshbaseSpace.md,
          vertical: MeshbaseSpace.sm,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              _markerIcon(kind),
              size: 20,
              color: enabled
                  ? _markerColor(kind)
                  : context.palette.textSecondary,
            ),
            const SizedBox(width: MeshbaseSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    contact.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: context.palette.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlRail(BuildContext context, MapMarker? selfMarker) {
    return Positioned(
      left: MeshbaseSpace.md,
      bottom: 52,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: MeshbaseSpace.xs,
        children: <Widget>[
          _MapControlButton(
            buttonKey: const ValueKey<String>('map-zoom-in'),
            tooltip: strings.mapZoomInTooltip,
            icon: const Icon(Icons.add),
            onPressed: () => _zoomBy(1),
          ),
          _MapControlButton(
            buttonKey: const ValueKey<String>('map-zoom-out'),
            tooltip: strings.mapZoomOutTooltip,
            icon: const Icon(Icons.remove),
            onPressed: () => _zoomBy(-1),
          ),
          _MapControlButton(
            buttonKey: const ValueKey<String>('map-fit-markers'),
            tooltip: strings.mapFitMarkersTooltip,
            icon: const Icon(Icons.crop_free),
            onPressed: _fitVisibleMarkers,
          ),
          if (selfMarker != null)
            _MapControlButton(
              buttonKey: const ValueKey<String>('map-center-self'),
              tooltip: strings.mapCenterOnSelfTooltip,
              icon: const Icon(Icons.settings_input_antenna),
              onPressed: () => _centerOnSelf(selfMarker),
            ),
        ],
      ),
    );
  }

  Widget _buildMyLocationButton(BuildContext context) {
    return Positioned(
      right: MeshbaseSpace.md,
      bottom: 52,
      child: Semantics(
        container: true,
        button: true,
        enabled: !_locatingPhone,
        label: strings.mapGoToMyLocationTooltip,
        child: ExcludeSemantics(
          child: _MapControlButton(
            buttonKey: const ValueKey<String>('map-my-location'),
            tooltip: strings.mapGoToMyLocationTooltip,
            onPressed: _locatingPhone ? null : _goToMyLocation,
            icon: _locatingPhone
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location),
          ),
        ),
      ),
    );
  }

  Widget _buildFilteredEmpty(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned(
      left: MeshbaseSpace.xl,
      // Leave the bottom-right corner clear for the location control.
      right: MeshbaseSpace.xl + 48,
      bottom: 68,
      child: Container(
        padding: const EdgeInsets.all(MeshbaseSpace.lg),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
          border: Border.all(color: context.palette.outline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              strings.mapFilteredEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: MeshbaseSpace.xs),
            Text(
              strings.mapFilteredEmptyBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.palette.textSecondary,
              ),
            ),
            const SizedBox(height: MeshbaseSpace.md),
            OutlinedButton.icon(
              key: const ValueKey<String>('map-filtered-clear'),
              onPressed: _clearFilters,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
              label: Text(strings.mapClearFiltersAction),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.messages;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: AdaptiveTitle(_region?.info.name ?? strings.tabMap),
        actions: <Widget>[
          MainTabToolbar(
            manualTopic: ManualTopic.map,
            model: widget.model,
            controller: widget.controller,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.model,
        builder: (BuildContext context, Widget? _) {
          final allMarkers = mapMarkersFromModel(widget.model);
          final markers = filterMapMarkers(
            widget.model,
            allMarkers,
            visibleKinds: _filters.visibleKinds,
            maxAgeHours: _filters.maxAgeHours,
            keyPrefixEnabled: _filters.keyPrefixEnabled,
            keyPrefix: _filters.keyPrefix,
          );
          final declutter = _declutterMarkers(markers);
          MapMarker? selected;
          for (final marker in markers) {
            if (marker.id == _selectedMarkerId) selected = marker;
          }
          final selectedContact = _contactForMarker(selected);
          final selfMarker = _selfMarker(markers);
          final identity = widget.model.device?.publicKeyHex;
          final visibleLayers = _layerRadio == identity
              ? _layers
              : <FieldKind, List<FieldPin>>{};
          final replay = _layerRadio == identity ? _replay : null;
          final topOffset = _tileError ? 76.0 : MeshbaseSpace.md;
          final layersActive =
              visibleLayers.isNotEmpty ||
              _trail != null ||
              _drawings.isNotEmpty;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _initialCenter,
                  initialZoom: _initialZoom,
                  initialCameraFit: _initialCameraFit,
                  onMapReady: _onMapReady,
                  onPositionChanged: _onMapPositionChanged,
                  minZoom: kMapMinZoom,
                  maxZoom: kMapMaxZoom,
                  backgroundColor: context.palette.surface,
                  backgroundGridOptions: null,
                ),
                children: <Widget>[
                  if (_region case final region?)
                    regionLayer(context, region.data)
                  else if (!_readingSource && !_sourceFailed)
                    buildMapTileLayer(
                      context,
                      tileProvider: _tileProvider,
                      reset: _tileReset.stream,
                      onTileError: _onTileError,
                      onTilePending: _onTilePending,
                    ),
                  MarkerLayer(
                    key: const ValueKey<String>('map-marker-layer'),
                    markers: <Marker>[
                      for (final item in declutter.items)
                        switch (item) {
                          MapSingleMarker(:final marker, :final isSelected) =>
                            _buildMarker(
                              marker,
                              overlapPrefix: declutter.overlapPrefixFor(marker),
                              selected: isSelected,
                            ),
                          MapCluster cluster => _buildClusterMarker(cluster),
                          MapOverlapStack stack => _buildStackMarker(stack),
                        },
                    ],
                  ),
                  if (declutter.labels.isNotEmpty)
                    MarkerLayer(
                      key: const ValueKey<String>('map-label-layer'),
                      markers: <Marker>[
                        for (final label in declutter.labels)
                          _buildLabelMarker(label),
                      ],
                    ),
                  if (_drawings.isNotEmpty || _draft != null)
                    drawingLayers(context, [..._drawings, ?_draft]),
                  if (_trail case final item?) trailLayer(context, item.trail),
                  if (visibleLayers.isNotEmpty)
                    fieldMarkers(context, visibleLayers),
                  if (widget.messagePoint case final point?)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: IgnorePointer(
                            child: Icon(
                              Icons.location_pin,
                              size: 44,
                              color: Theme.of(context).colorScheme.primary,
                              semanticLabel:
                                  strings.fieldLayersSharedCoordinates,
                            ),
                          ),
                        ),
                      ],
                    ),
                  // The phone's own position is a separate layer: it is not a
                  // MeshCore node, so it never joins declutter/clustering or
                  // the "N shown / contact / self" legend.
                  if (_phoneLocation != null)
                    MarkerLayer(
                      key: const ValueKey<String>('map-phone-location-layer'),
                      markers: <Marker>[
                        _buildPhoneLocationMarker(
                          _phoneLocation!.point,
                          _phoneLocation!.capturedAt,
                          _phoneLocationLabel(_phoneLocation!.capturedAt),
                        ),
                      ],
                    ),
                  if (_region case final region?)
                    SimpleAttributionLayer(
                      backgroundColor: context.palette.surface,
                      builder: (_) => Text(
                        region.info.credit,
                        style: theme.textTheme.labelSmall,
                      ),
                    )
                  else if (!_readingSource && !_sourceFailed)
                    buildMapAttribution(context),
                ],
              ),
              if (_tileError)
                _buildTileErrorStrip()
              else if (_hasPendingTile)
                _buildTileLoadingIndicator(),
              if (_draft case final draft?) ...[
                Center(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.palette.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.add,
                        size: 28,
                        color: context.palette.accent,
                      ),
                    ),
                  ),
                ),
                DrawingTools(
                  draft: draft,
                  center: () => _mapController.camera.center,
                  update: (item) => setState(() => _draft = item),
                  finish: (item) => setState(() {
                    if (item != null) _drawings.add(item);
                    _draft = null;
                    _selectedMarkerId = null;
                  }),
                  save: (d, label) async =>
                      DrawingStore(await FieldStore.open()).save(d, label),
                ),
              ] else ...[
                if (_drawings.isEmpty &&
                    allMarkers.isEmpty &&
                    _region == null &&
                    _trail == null &&
                    visibleLayers.isEmpty)
                  Positioned(
                    left: MeshbaseSpace.xl,
                    // Leave the bottom-right corner clear for the location control.
                    right: MeshbaseSpace.xl + 48,
                    bottom: 68,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.all(MeshbaseSpace.lg),
                        decoration: BoxDecoration(
                          color: context.palette.surface,
                          borderRadius: BorderRadius.circular(
                            MeshbaseRadius.lg,
                          ),
                          border: Border.all(color: context.palette.outline),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              strings.mapEmptyTitle,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: MeshbaseSpace.xs),
                            Text(
                              strings.mapEmptyBody,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: context.palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (allMarkers.isNotEmpty && markers.isEmpty)
                  _buildFilteredEmpty(context),
                _buildAppliedFilterBar(context, topOffset),
                _buildLegend(
                  context,
                  markers,
                  _filters.activeCount == 0 ? topOffset : topOffset + 52,
                ),
                _buildFilterButton(context, topOffset),
                if (_selectedMarkerId == null && replay == null)
                  Positioned(
                    right: MeshbaseSpace.md,
                    bottom: 106,
                    child: _MapControlButton(
                      buttonKey: const ValueKey<String>('map-layers-button'),
                      tooltip: strings.fieldLayersFieldLayers,
                      active: layersActive,
                      onPressed: () => _openLayers(),
                      icon: Badge.count(
                        count:
                            visibleLayers.length +
                            (_trail == null ? 0 : 1) +
                            _drawings.length,
                        isLabelVisible: layersActive,
                        child: const Icon(Icons.layers_outlined),
                      ),
                    ),
                  ),
                Positioned(
                  right: MeshbaseSpace.md,
                  top: topOffset + 52,
                  child: _MapControlButton(
                    buttonKey: const ValueKey<String>('map-offline-button'),
                    tooltip: strings.mapOfflineMaps,
                    active: _region != null,
                    onPressed: _readingSource ? null : _manageMaps,
                    icon: Icon(
                      _region == null
                          ? Icons.file_download_outlined
                          : Icons.offline_pin_outlined,
                    ),
                  ),
                ),
                _buildSearchButton(context, topOffset),
                if (_searchOpen) _buildSearchPanel(context, markers, topOffset),
                if (_stateLoadFailed)
                  Positioned(
                    left: MeshbaseSpace.md,
                    right: MeshbaseSpace.md,
                    bottom: selected != null ? 300 : 110,
                    child: Material(
                      key: const ValueKey<String>('map-state-load-error'),
                      color: context.palette.warningContainer,
                      borderRadius: BorderRadius.circular(MeshbaseRadius.md),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MeshbaseSpace.md,
                          vertical: MeshbaseSpace.sm,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: context.palette.textPrimary,
                            ),
                            const SizedBox(width: MeshbaseSpace.xs),
                            Expanded(
                              child: Text(
                                strings.mapStateLoadError,
                                maxLines: 2,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (selected == null && replay == null && markers.isNotEmpty)
                  _buildControlRail(context, selfMarker),
                if (selected == null && replay == null)
                  _buildMyLocationButton(context),
                if (selected == null && replay != null && !_searchOpen)
                  Positioned(
                    left: MeshbaseSpace.md,
                    right: MeshbaseSpace.md,
                    bottom: 52,
                    child: _buildBoundedOverlay(
                      context,
                      maxWidth: 560,
                      semanticLabel: strings.mapObservedPath,
                      child: TraceReplay(
                        key: ObjectKey(replay),
                        trace: replay,
                        model: widget.model,
                        focus: (point) => _mapController.move(point, 15),
                        close: () => setState(() => _replay = null),
                      ),
                    ),
                  ),
                if (selected != null)
                  Positioned(
                    left: MeshbaseSpace.md,
                    right: MeshbaseSpace.md,
                    bottom: 52,
                    child: _buildBoundedOverlay(
                      context,
                      maxWidth: 560,
                      semanticLabel: strings.mapMarkerCardTitle,
                      child: _buildMarkerCard(
                        context,
                        selected,
                        selectedContact,
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildBoundedOverlay(
    BuildContext context, {
    required double maxWidth,
    required String semanticLabel,
    required Widget child,
  }) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * 0.4,
        ),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: semanticLabel,
          child: Scrollbar(child: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }
}

class _MapLifecycleObserver with WidgetsBindingObserver {
  _MapLifecycleObserver({required this.onHidden, required this.onResumed});

  final VoidCallback onHidden;
  final VoidCallback onResumed;

  bool _paused = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _paused = true;
      onHidden();
    } else if (state == AppLifecycleState.resumed && _paused) {
      _paused = false;
      onResumed();
    }
  }
}

/// How old a phone location fix is, in the map marker's own wording:
/// `just now`, `3 min ago`, `2 h ago`, `3 d ago`.
String _mapPhoneAge(DateTime capturedAt, DateTime now) {
  final elapsed = now.difference(capturedAt);
  if (elapsed.isNegative || elapsed.inMinutes < 1)
    return strings.chatMessageJustNow;
  if (elapsed.inHours < 1) return strings.mapMinAgo(elapsed.inMinutes);
  if (elapsed.inDays < 1) return strings.mapHAgo(elapsed.inHours);
  return strings.mapDAgo(elapsed.inDays);
}

class _MapInfoLine extends StatelessWidget {
  const _MapInfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.palette.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// One style for every control that floats over the map: a surface tile with
/// a text-coloured icon, the same elevation and a 48 dp target. [active]
/// spends the accent on a control that is switched on (filters, layers,
/// offline map, open search), never on a resting action.
class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.buttonKey,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final Key buttonKey;
  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return IconButton(
      key: buttonKey,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      style: IconButton.styleFrom(
        backgroundColor: palette.surface,
        disabledBackgroundColor: palette.surface,
        foregroundColor: active ? palette.accent : palette.textPrimary,
        disabledForegroundColor: palette.textSecondary,
        elevation: 4,
        shadowColor: palette.shadow,
        fixedSize: const Size.square(MeshbaseTarget.minSize),
        minimumSize: const Size.square(MeshbaseTarget.minSize),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MeshbaseRadius.md),
        ),
      ),
    );
  }
}
