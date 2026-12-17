import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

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
