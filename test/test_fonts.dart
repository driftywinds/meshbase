import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Registers the vendored Roboto files in `test/fonts/` as the `Roboto`
/// family for the calling test file.
///
/// A widget test otherwise lays text out with the square-glyph test font,
/// whose advances are roughly twice Roboto's. Layout tests about phone-width
/// wrapping and badge geometry need the metrics the app has on a device, so
/// these files are copied unmodified from Flutter 3.50.3's material fonts
/// (`bin/cache/artifacts/material_fonts`; Apache-2.0, see
/// `test/fonts/roboto_license.txt`). They live in the repo because a
/// widget-test runner's SDK cache does not guarantee those artifacts are
/// downloaded.
Future<void> loadRobotoForTests() async {
  final FontLoader loader = FontLoader('Roboto');
  for (final String name in <String>[
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
  ]) {
    final File file = File('${Directory.current.path}/test/fonts/$name');
    if (!file.existsSync()) {
      throw StateError(
        'Vendored Roboto test font not found at ${file.path}; run the test '
        'from the package root.',
      );
    }
    loader.addFont(
      Future<ByteData>.value(ByteData.sublistView(file.readAsBytesSync())),
    );
  }
  await loader.load();
}

/// Registers the same Roboto files as the app's generic `monospace` family
/// for layout tests that need real monospace advances on the test runner.
Future<void> loadMonospaceForTests() async {
  final FontLoader loader = FontLoader('monospace');
  for (final String name in <String>[
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
  ]) {
    final File file = File('${Directory.current.path}/test/fonts/$name');
    if (!file.existsSync()) {
      throw StateError(
        'Vendored Roboto test font not found at ${file.path}; run the test '
        'from the package root.',
      );
    }
    loader.addFont(
      Future<ByteData>.value(ByteData.sublistView(file.readAsBytesSync())),
    );
  }
  await loader.load();
}
