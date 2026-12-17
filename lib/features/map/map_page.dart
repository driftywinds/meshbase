// Tile URL and dark tile filter adapted from zjs81/meshcore-open at
// 89c1fb85791b48a80095213ea971cc8ff0299944.
// Copyright (c) 2025 zjs81. MIT License; see third_party/meshcore-open/LICENSE.
import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import 'map_markers.dart';

/// The Maps destination: an OpenStreetMap base layer using Meshbase's dark
/// theme and the map's reported-location state.
class MapPage extends StatefulWidget {
  const MapPage({
    required this.model,
    this.controller,
    this.tileProvider,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  /// Test seam: inject an offline tile provider so widget tests never touch
  /// the network or the cache plugin.
  final TileProvider? tileProvider;

  static const String _userAgent =
      'Meshbase (+https://github.com/driftywinds/meshbase)';

  /// The production network provider with Meshbase's app-identifying
  /// User-Agent required by OpenStreetMap's tile policy.
  static NetworkTileProvider defaultTileProvider() =>
      NetworkTileProvider(headers: <String, String>{'User-Agent': _userAgent});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  static const String _tileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  // Adapted from meshcore-open's dark map filter.
  static const ColorFilter _darkMapFilter = ColorFilter.matrix(<double>[
    -0.0850,
    -0.2861,
    -0.0289,
    0,
    120,
    -0.0957,
    -0.3218,
    -0.0325,
    0,
    140,
    -0.1169,
    -0.3934,
    -0.0397,
    0,
    170,
    0,
    0,
    0,
    1,
    0,
  ]);

  late final TileProvider _tileProvider =
      widget.tileProvider ?? MapPage.defaultTileProvider();
  final StreamController<void> _tileReset = StreamController<void>.broadcast();
  bool _tileError = false;
  late final LatLng _initialCenter;
  late final double _initialZoom;
  late final CameraFit? _initialCameraFit;

  @override
  void initState() {
    super.initState();
    final initial = mapMarkersFromModel(widget.model);
    if (initial.isEmpty) {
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
  }

  @override
  void dispose() {
    unawaited(_tileReset.close());
    super.dispose();
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted || _tileError) return;
    setState(() => _tileError = true);
  }

  void _retryTiles() {
    if (!mounted) return;
    setState(() => _tileError = false);
    _tileReset.add(null);
  }

  Color _markerColor(MapMarkerKind kind) => switch (kind) {
    MapMarkerKind.self => MeshbaseColors.surface,
    MapMarkerKind.chat => MeshbaseMapColors.chat,
    MapMarkerKind.repeater => MeshbaseMapColors.repeater,
    MapMarkerKind.roomServer => MeshbaseMapColors.roomServer,
    MapMarkerKind.sensor => MeshbaseMapColors.sensor,
    MapMarkerKind.unknown => MeshbaseColors.surfaceRaised,
  };

  IconData _markerIcon(MapMarkerKind kind) => switch (kind) {
    MapMarkerKind.self => Icons.person_pin_circle,
    MapMarkerKind.chat => Icons.person,
    MapMarkerKind.repeater => Icons.router,
    MapMarkerKind.roomServer => Icons.meeting_room,
    MapMarkerKind.sensor => Icons.sensors,
    MapMarkerKind.unknown => Icons.device_unknown,
  };

  Marker _buildMarker(MapMarker marker) {
    return Marker(
      point: marker.point,
      width: 40,
      height: 40,
      child: Semantics(
        container: true,
        label: marker.semanticsLabel,
        child: ExcludeSemantics(
          child: Container(
            key: ValueKey<String>('map-marker-${marker.id}'),
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _markerColor(marker.kind),
              border: Border.all(color: MeshbaseColors.textPrimary, width: 2.5),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: MeshbaseColors.ground.withValues(alpha: 0.7),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              _markerIcon(marker.kind),
              color: marker.isSelf
                  ? MeshbaseColors.accent
                  : MeshbaseColors.textPrimary,
              size: 19,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.tabMap)),
      body: ListenableBuilder(
        listenable: widget.model,
        builder: (BuildContext context, Widget? _) {
          final markers = mapMarkersFromModel(widget.model);
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              FlutterMap(
                options: MapOptions(
                  initialCenter: _initialCenter,
                  initialZoom: _initialZoom,
                  initialCameraFit: _initialCameraFit,
                  minZoom: 2,
                  maxZoom: 19,
                  backgroundColor: MeshbaseColors.surface,
                  backgroundGridOptions: null,
                ),
                children: <Widget>[
                  ColorFiltered(
                    colorFilter: _darkMapFilter,
                    child: TileLayer(
                      urlTemplate: _tileUrl,
                      tileProvider: _tileProvider,
                      userAgentPackageName: 'com.dw.meshbase',
                      maxZoom: 19,
                      reset: _tileReset.stream,
                      errorTileCallback: _onTileError,
                    ),
                  ),
                  MarkerLayer(
                    markers: <Marker>[
                      for (final marker in markers) _buildMarker(marker),
                    ],
                  ),
                  SimpleAttributionLayer(
                    alignment: Alignment.bottomRight,
                    backgroundColor: MeshbaseColors.surface,
                    foregroundColor: MeshbaseColors.textSecondary,
                    builder: (BuildContext context) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          Strings.mapAttribution,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: MeshbaseColors.textSecondary,
                          ),
                        ),
                        Text(
                          Strings.mapCopyrightUrl,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: MeshbaseColors.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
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
                      text: Strings.mapTileError,
                      icon: Icons.cloud_off_outlined,
                      tone: BannerTone.warning,
                      action: TextButton(
                        onPressed: _retryTiles,
                        child: const Text(Strings.mapRetryAction),
                      ),
                    ),
                  ),
                ),
              if (markers.isEmpty)
                Positioned(
                  left: MeshbaseSpace.xl,
                  right: MeshbaseSpace.xl,
                  bottom: 68,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.all(MeshbaseSpace.lg),
                      decoration: BoxDecoration(
                        color: MeshbaseColors.surface,
                        borderRadius: BorderRadius.circular(MeshbaseRadius.lg),
                        border: Border.all(color: MeshbaseColors.outline),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            Strings.mapEmptyTitle,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: MeshbaseSpace.xs),
                          Text(
                            Strings.mapEmptyBody,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: MeshbaseColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
