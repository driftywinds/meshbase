import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
  FakeMapTileProvider({this.fail = false, this.pending = false});

  bool fail;

  /// When true the tile image stays unresolved, like a request in flight.
  bool pending;
  int requests = 0;
  final List<Completer<ImageInfo>> _pending = <Completer<ImageInfo>>[];

  /// Releases every pending tile with a real decoded transparent image.
  ///
  /// Call [resolvePending] to release the completers and then
  /// [finishPending] inside `tester.runAsync` to decode the image.
  void resolvePending() {
    pending = false;
    _decodeCompleter = Completer<ImageInfo>();
    for (final pending in _pending) {
      if (!pending.isCompleted) pending.complete(_decodeCompleter!.future);
    }
    _pending.clear();
  }

  Completer<ImageInfo>? _decodeCompleter;

  /// Decodes the transparent image and completes [resolvePending]'s tiles.
  Future<void> finishPending() async {
    final completer = _decodeCompleter;
    if (completer == null) return;
    _decodeCompleter = null;
    final imageCompleter = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.fromList(<int>[0, 0, 0, 0]),
      1,
      1,
      ui.PixelFormat.rgba8888,
      imageCompleter.complete,
    );
    completer.complete(ImageInfo(image: await imageCompleter.future));
  }

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    requests++;
    if (fail) {
      return MemoryImage(Uint8List.fromList(<int>[0, 1, 2, 3]));
    }
    if (pending) {
      final completer = Completer<ImageInfo>();
      _pending.add(completer);
      return _PendingImage(completer);
    }
    return MemoryImage(TileProvider.transparentImage);
  }
}

/// An [ImageProvider] whose load stays open until its completer resolves.
class _PendingImage extends ImageProvider<_PendingImage> {
  _PendingImage(this._completer);

  final Completer<ImageInfo> _completer;

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) async =>
      this;

  @override
  ImageStreamCompleter loadImage(
    _PendingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_completer.future);
}
