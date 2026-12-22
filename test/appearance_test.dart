import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/theme/motion.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('a selection click is skipped with reduced motion', (
    tester,
  ) async {
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    for (final disabled in [true, false]) {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: disabled),
          child: const SizedBox(),
        ),
      );
      await selectionFeedback(tester.element(find.byType(SizedBox)));
      expect(
        calls.where((m) => m == 'HapticFeedback.vibrate'),
        hasLength(disabled ? 0 : 1),
      );
    }
  });

  testWidgets('reduced motion suppresses theme transitions', (tester) async {
    for (final disabled in [true, false]) {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: disabled),
          child: const SizedBox(),
        ),
      );
      expect(
        motionDuration(
          tester.element(find.byType(SizedBox)),
          kThemeAnimationDuration,
        ),
        disabled ? Duration.zero : kThemeAnimationDuration,
      );
    }
  });

  test('edge-to-edge bars adapt their icons for light and dark surfaces', () {
    for (final theme in [MeshbaseTheme.dark(), MeshbaseTheme.light()]) {
      final bars = theme.appBarTheme.systemOverlayStyle!;
      expect(bars.statusBarColor, Colors.transparent);
      expect(bars.systemNavigationBarColor, Colors.transparent);
      expect(bars.systemNavigationBarIconBrightness, isNot(theme.brightness));
      expect(bars.statusBarIconBrightness, isNot(theme.brightness));
    }
  });

  test('both adaptive icon shapes support monochrome themed launchers', () {
    for (final name in ['ic_launcher', 'ic_launcher_round']) {
      final xml = File('android/app/src/main/res/mipmap-anydpi-v33/$name.xml')
          .readAsStringSync();
      expect(
        xml,
        contains(
          '<monochrome android:drawable="@drawable/ic_launcher_monochrome"',
        ),
      );
      expect(xml, contains('<background'));
      expect(xml, contains('<foreground'));
    }
  });

  test('the themed launcher layer is the bare logo, not the icon tile', () {
    // Launchers tint this layer by alpha alone. An opaque tile behind the
    // globe turns the whole icon into one solid block.
    final layer = File(
      'android/app/src/main/res/drawable/ic_launcher_monochrome.xml',
    ).readAsStringSync();
    final logo = File('assets/meshbase-logo.svg').readAsStringSync();
    final path = RegExp(' d="([^"]+)"').firstMatch(logo)!.group(1)!;
    expect(RegExp('<path').allMatches(layer), hasLength(1));
    expect(layer, contains('android:pathData="$path"'));
  });

  test(
    'wallpaper accents keep semantic surfaces, retain contrast and are opt in',
    () async {
      final model = AppModel();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (db, _) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      addTearDown(store.close);
      expect(model.systemAccent, isFalse);
      expect(await store.loadSystemAccent(), isFalse);
      await store.saveSystemAccent(true);
      expect(await store.loadSystemAccent(), isTrue);
      for (final mode in Brightness.values) {
        for (final seed in [0xff102233, 0xffefbf80, -112233]) {
          final theme = MeshbaseTheme.wallpaper(mode, seed);
          final p = MeshbasePalette.fromTheme(theme);
          expect(
            p.ground,
            mode == Brightness.dark
                ? MeshbasePalette.dark.ground
                : MeshbasePalette.light.ground,
          );
          final a = p.accent.computeLuminance() + .05;
          final b = p.onAccent.computeLuminance() + .05;
          expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
        }
      }
    },
  );
}
