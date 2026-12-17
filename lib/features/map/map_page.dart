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

  static bool _plausibleE6(int? latE6, int? lonE6) {
    if (latE6 == null || lonE6 == null) return false;
    final lat = latE6 / 1e6;
    final lon = lonE6 / 1e6;
    const epsilon = 1e-6;
    return (lat.abs() > epsilon || lon.abs() > epsilon) &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;
  }

  bool _hasReportedLocation(AppModel model) {
    final device = model.device;
    if (device != null && _plausibleE6(device.latE6, device.lonE6)) {
      return true;
    }
    for (final contact in model.contacts) {
      if (_plausibleE6(contact.latE6, contact.lonE6)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Strings.tabMap)),
      body: ListenableBuilder(
        listenable: widget.model,
        builder: (BuildContext context, Widget? _) {
          final hasLocations = _hasReportedLocation(widget.model);
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              FlutterMap(
                options: const MapOptions(
                  initialCenter: LatLng(0, 0),
                  initialZoom: 2,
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
              if (!hasLocations)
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
