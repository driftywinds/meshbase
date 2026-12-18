import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The marker layer that renders decluttered markers (not labels).
const Key mapMarkerLayerKey = ValueKey<String>('map-marker-layer');

/// The separate, non-interactive label layer.
const Key mapLabelLayerKey = ValueKey<String>('map-label-layer');

/// The floating bottom marker card.
const Key mapMarkerCardKey = ValueKey<String>('map-marker-card');

/// Reads the decluttered marker layer by key. The label layer is separate, so
/// `find.byType(MarkerLayer)` is ambiguous; tests should use this helper.
MarkerLayer mapMarkerLayerOf(WidgetTester tester) =>
    tester.widget<MarkerLayer>(find.byKey(mapMarkerLayerKey));

/// Offline tile provider for map widget tests: never touches HTTP or cache.
class FakeMapTileProvider extends TileProvider {
  FakeMapTileProvider({this.fail = false});

  bool fail;
  int requests = 0;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    requests++;
    if (fail) {
      return MemoryImage(Uint8List.fromList(<int>[0, 1, 2, 3]));
    }
    return MemoryImage(TileProvider.transparentImage);
  }
}
