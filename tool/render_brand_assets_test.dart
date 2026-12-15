import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Renders the supplied app-icon SVG into Android launcher assets.
///
/// Run explicitly after changing `assets/meshbase-app-icon.svg`:
///
///   flutter test tool/render_brand_assets_test.dart
///
/// The generated PNGs are committed; CI does not run this file (it only runs
/// `test/`), so the render step stays deliberate.
Widget _identity({required Widget child}) => child;

void main() {
  const densities = <String, int>{
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  const foregroundSizes = <String, int>{
    'mdpi': 108,
    'hdpi': 162,
    'xhdpi': 216,
    'xxhdpi': 324,
    'xxxhdpi': 432,
  };
  final svg = File('assets/meshbase-app-icon.svg').readAsStringSync();
  final boundaryKey = GlobalKey();

  Future<void> render(
    WidgetTester tester, {
    required int pixels,
    required String path,
    required Color background,
    double contentScale = 1,
    bool circular = false,
  }) async {
    tester.view.physicalSize = Size(pixels.toDouble(), pixels.toDouble());
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: (circular ? ClipOval.new : _identity)(
              child: Container(
                width: pixels.toDouble(),
                height: pixels.toDouble(),
                color: background,
                child: Padding(
                  padding: EdgeInsets.all(pixels * (1 - contentScale) / 2),
                  child: SvgPicture.string(svg, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    // toImage needs the real engine loop; fake-async pumps never complete it.
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(data!.buffer.asUint8List());
    });
  }

  testWidgets('render launcher icons', (tester) async {
    for (final entry in densities.entries) {
      final size = entry.value;
      await render(
        tester,
        pixels: size,
        path: 'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png',
        background: Colors.transparent,
      );
      await render(
        tester,
        pixels: size,
        path:
            'android/app/src/main/res/mipmap-${entry.key}/ic_launcher_round.png',
        background: Colors.transparent,
        circular: true,
      );
    }
    for (final entry in foregroundSizes.entries) {
      await render(
        tester,
        pixels: entry.value,
        path:
            'android/app/src/main/res/mipmap-${entry.key}/ic_launcher_foreground.png',
        background: Colors.transparent,
        contentScale: 0.66,
      );
    }
  });
}
