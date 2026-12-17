// Tile URL and dark tile filter adapted from zjs81/meshcore-open at
// 89c1fb85791b48a80095213ea971cc8ff0299944.
// Copyright (c) 2025 zjs81. MIT License; see third_party/meshcore-open/LICENSE.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/mesh_widgets.dart';
import '../../core/app_model.dart';
import '../../core/chat_message.dart';
import '../../core/radio/radio_controller.dart';
import '../../core/strings.dart';
import '../chats/thread_route.dart';
import '../contacts/contact_detail_page.dart';
import 'map_markers.dart';

/// The Maps destination: an OpenStreetMap base layer using Meshbase's dark
/// theme and the map's reported-location state.
class MapPage extends StatefulWidget {
  const MapPage({
    required this.model,
    this.controller,
    this.tileProvider,
    this.mapController,
    super.key,
  });

  final AppModel model;
  final RadioController? controller;

  /// Test seam: inject an offline tile provider so widget tests never touch
  /// the network or the cache plugin.
  final TileProvider? tileProvider;

  /// Test seam for programmatic map movements; the page owns one if omitted.
  final MapController? mapController;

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
  late final MapController _mapController =
      widget.mapController ?? MapController();
  late final bool _ownsMapController = widget.mapController == null;
  final StreamController<void> _tileReset = StreamController<void>.broadcast();
  bool _tileError = false;
  String? _selectedMarkerId;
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
    if (_ownsMapController) _mapController.dispose();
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
        button: true,
        label: marker.semanticsLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectMarker(marker.id),
          child: ExcludeSemantics(
            child: Container(
              key: ValueKey<String>('map-marker-${marker.id}'),
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _markerColor(marker.kind),
                border: Border.all(
                  color: MeshbaseColors.textPrimary,
                  width: 2.5,
                ),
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
      ),
    );
  }

  void _selectMarker(String id) {
    setState(() => _selectedMarkerId = id);
  }

  void _closeCard() {
    setState(() => _selectedMarkerId = null);
  }

  void _centerOn(MapMarker marker) {
    final zoom = math.max(_mapController.camera.zoom, 14.0);
    _mapController.move(marker.point, zoom);
  }

  Future<void> _copyCoordinates(BuildContext context, MapMarker marker) async {
    await Clipboard.setData(
      ClipboardData(text: formatMapCoordinates(marker.point)),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(Strings.copiedToClipboard)));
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
      color: MeshbaseColors.surface,
      elevation: 8,
      shadowColor: MeshbaseColors.ground,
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
                      color: MeshbaseColors.textPrimary,
                      width: 2.5,
                    ),
                  ),
                  child: Icon(
                    _markerIcon(marker.kind),
                    color: isSelf
                        ? MeshbaseColors.accent
                        : MeshbaseColors.textPrimary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: MeshbaseSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        marker.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        marker.kindLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: MeshbaseColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: Strings.closeAction,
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
                    label: Strings.positionLabel,
                    value: formatMapCoordinates(marker.point),
                  ),
                  if (!isSelf) ...<Widget>[
                    _MapInfoLine(
                      label: Strings.lastHeardLabel,
                      value: contact?.lastAdvert == null
                          ? '—'
                          : formatAge(contact!.lastAdvert!),
                    ),
                    _MapInfoLine(
                      label: Strings.connectionLabel,
                      value: contact?.pathLabel ?? '—',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: MeshbaseSpace.sm),
            if (!isSelf && contact != null) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openChat(context, contact),
                      icon: const Icon(Icons.chat_bubble_outline, size: 18),
                      label: const Text(Strings.mapOpenChatAction),
                    ),
                  ),
                  const SizedBox(width: MeshbaseSpace.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openDetails(context, contact),
                      icon: const Icon(Icons.info_outline, size: 18),
                      label: const Text(Strings.contactDetailsSection),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MeshbaseSpace.xs),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton.icon(
                  onPressed: () => _centerOn(marker),
                  icon: const Icon(Icons.my_location, size: 18),
                  label: const Text(Strings.mapCenterAction),
                ),
                TextButton.icon(
                  onPressed: () => _copyCoordinates(context, marker),
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text(Strings.copyAction),
                ),
              ],
            ),
          ],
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
          MapMarker? selected;
          for (final marker in markers) {
            if (marker.id == _selectedMarkerId) selected = marker;
          }
          final selectedContact = selected == null || selected.isSelf
              ? null
              : widget.model.contactById(selected.id);
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              FlutterMap(
                mapController: _mapController,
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
              if (selected != null)
                Positioned(
                  left: MeshbaseSpace.md,
                  right: MeshbaseSpace.md,
                  bottom: 52,
                  child: _buildMarkerCard(context, selected, selectedContact),
                ),
            ],
          );
        },
      ),
    );
  }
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
                color: MeshbaseColors.textSecondary,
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
