// Tile URL and dark tile filter adapted from zjs81/meshcore-open at
// 89c1fb85791b48a80095213ea971cc8ff0299944.
// Copyright (c) 2025 zjs81. MIT License; see third_party/meshcore-open/LICENSE.
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/meshbase_theme.dart';
import '../../app/widgets/manual_help.dart';
import '../../core/strings.dart';

/// The OpenStreetMap tile layer shared by the Map tab and the location picker.
const String kMapTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Zoom bounds used by both maps. [kMapMaxZoom] is also the tile layer's
/// ceiling, so moving past it would only over-scale the last tiles.
const double kMapMinZoom = 2;
const double kMapMaxZoom = 19;

/// Zoom used when centring on a point of interest. It is the value the Map
/// tab's "Center on radio location" and search-result actions already use.
const double kMapCentredZoom = 14;

/// The app-identifying User-Agent that OpenStreetMap's tile policy requires.
const String _tileUserAgent =
    'Meshbase (+https://github.com/driftywinds/meshbase)';

const String _tileUserAgentPackageName = 'com.dw.meshbase';

/// The production tile provider with Meshbase's app-identifying User-Agent.
NetworkTileProvider defaultMapTileProvider() => NetworkTileProvider(
  headers: <String, String>{'User-Agent': _tileUserAgent},
);

/// Adapted from meshcore-open's dark map filter. Only applied in the dark
/// theme; light mode shows the tiles in their own colours (ADR-0007).
const ColorFilter kMapDarkFilter = ColorFilter.matrix(<double>[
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

/// The OpenStreetMap base layer, coloured for the active theme.
///
/// [reset], [onTileError] and [onTilePending] stay per-screen because the Map
/// tab and the location picker each report tile state in their own layout.
///
/// Pending tiles render as a hatched surface instead of transparent, so an
/// in-flight square cannot be mistaken for dark land on the base map.
Widget buildMapTileLayer(
  BuildContext context, {
  required TileProvider tileProvider,
  Stream<void>? reset,
  void Function(TileImage tile, Object error, StackTrace? stackTrace)?
  onTileError,
  void Function(TileImage tile)? onTilePending,
}) {
  final palette = context.palette;
  final tiles = TileLayer(
    urlTemplate: kMapTileUrl,
    tileProvider: tileProvider,
    userAgentPackageName: _tileUserAgentPackageName,
    maxZoom: kMapMaxZoom,
    reset: reset,
    errorTileCallback: onTileError,
    tileBuilder: (BuildContext context, Widget tileWidget, TileImage tile) {
      onTilePending?.call(tile);
      if (!tile.loadError && tile.imageInfo == null) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surfaceHigh,
            border: Border.all(color: palette.outline, width: 0.5),
          ),
        );
      }
      return tileWidget;
    },
  );
  if (Theme.of(context).brightness == Brightness.dark) {
    return ColorFiltered(colorFilter: kMapDarkFilter, child: tiles);
  }
  return tiles;
}

/// The OpenStreetMap credit the tile policy asks for, placed bottom-right on
/// the map: one line that stays visible and opens the copyright page. The Map
/// tab and the location picker show the same credit.
Widget buildMapAttribution(BuildContext context) {
  final palette = context.palette;
  return Align(
    alignment: Alignment.bottomRight,
    child: Semantics(
      link: true,
      child: Material(
        color: palette.surface,
        child: InkWell(
          key: const ValueKey<String>('map-attribution'),
          onTap: () => openMapCopyright(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MeshbaseSpace.sm,
              vertical: MeshbaseSpace.xs,
            ),
            child: Text(
              context.messages.mapAttribution,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: palette.textSecondary),
            ),
          ),
        ),
      ),
    ),
  );
}
