import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/core/theme_preference.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/contacts/contact_qr_page.dart';
import 'package:meshbase/features/map/map_page.dart';
import 'package:meshbase/features/settings/settings_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

Future<({AppStore store, Database db})> _openStore() async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  return (store: AppStore(db), db: db);
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void _expectContrast(
  Color foreground,
  Color background, {
  double minimum = 4.5,
  String? reason,
}) {
  expect(
    _contrast(foreground, background),
    greaterThanOrEqualTo(minimum),
    reason: reason ?? 'contrast of $foreground on $background',
  );
}

void _expectPaletteColors(MeshbasePalette actual) {
  const expected = MeshbasePalette.dark;
  expect(actual.ground, expected.ground);
  expect(actual.terminal, expected.terminal);
  expect(actual.surface, expected.surface);
  expect(actual.surfaceRaised, expected.surfaceRaised);
  expect(actual.surfaceHigh, expected.surfaceHigh);
  expect(actual.outline, expected.outline);
  expect(actual.outlineStrong, expected.outlineStrong);
  expect(actual.textPrimary, expected.textPrimary);
  expect(actual.textSecondary, expected.textSecondary);
  expect(actual.accent, expected.accent);
  expect(actual.accentContainer, expected.accentContainer);
  expect(actual.onAccentContainer, expected.onAccentContainer);
  expect(actual.onAccent, expected.onAccent);
  expect(actual.danger, expected.danger);
  expect(actual.dangerContainer, expected.dangerContainer);
  expect(actual.onDangerContainer, expected.onDangerContainer);
  expect(actual.onDanger, expected.onDanger);
  expect(actual.warning, expected.warning);
  expect(actual.warningContainer, expected.warningContainer);
  expect(actual.ownBubble, expected.ownBubble);
  expect(actual.incomingBubble, expected.incomingBubble);
  expect(actual.onOwnBubble, expected.onOwnBubble);
  expect(actual.onOwnBubbleMuted, expected.onOwnBubbleMuted);
  expect(actual.mapChat, expected.mapChat);
  expect(actual.mapRepeater, expected.mapRepeater);
  expect(actual.mapRoomServer, expected.mapRoomServer);
  expect(actual.mapSensor, expected.mapSensor);
  expect(actual.shadow, expected.shadow);
  for (var i = 0; i < expected.tones.length; i++) {
    expect(actual.tones[i].background, expected.tones[i].background);
    expect(actual.tones[i].foreground, expected.tones[i].foreground);
  }
}

void main() {
  sqfliteFfiInit();

  group('theme palette', () {
    test('the default dark palette keeps its core colours', () {
      // The original ADR-0002 hand-tuned dark tokens, pinned here so Dark
      // remains the unchanged default after ADR-0007 added light mode.
      expect(MeshbasePalette.dark.ground, const Color(0xFF0E0F11));
      expect(MeshbasePalette.dark.terminal, const Color(0xFF07080A));
      expect(MeshbasePalette.dark.surface, const Color(0xFF16181B));
      expect(MeshbasePalette.dark.surfaceRaised, const Color(0xFF212429));
      expect(MeshbasePalette.dark.surfaceHigh, const Color(0xFF2B2F35));
      expect(MeshbasePalette.dark.outline, const Color(0xFF2A2D32));
      expect(MeshbasePalette.dark.outlineStrong, const Color(0xFF565B62));
      expect(MeshbasePalette.dark.textPrimary, const Color(0xFFF2F3F5));
      expect(MeshbasePalette.dark.textSecondary, const Color(0xFF9AA0A6));
      expect(MeshbasePalette.dark.accent, const Color(0xFF6FD08C));
      expect(MeshbasePalette.dark.accentContainer, const Color(0xFF1B3A28));
      expect(MeshbasePalette.dark.onAccentContainer, const Color(0xFFA9E8BD));
      expect(MeshbasePalette.dark.onAccent, MeshbasePalette.dark.ground);
      expect(MeshbasePalette.dark.danger, const Color(0xFFE5615F));
      expect(MeshbasePalette.dark.dangerContainer, const Color(0xFF4A1F1E));
      expect(MeshbasePalette.dark.onDangerContainer, const Color(0xFFFFB4B1));
      expect(MeshbasePalette.dark.warning, const Color(0xFFE3B341));
      expect(MeshbasePalette.dark.warningContainer, const Color(0xFF3A2F12));
      expect(MeshbasePalette.dark.onOwnBubble, const Color(0xFFFFFFFF));
      expect(MeshbasePalette.dark.onOwnBubbleMuted, const Color(0xD9FFFFFF));
      expect(MeshbasePalette.dark.mapChat, const Color(0xFF0EA5E9));
      expect(MeshbasePalette.dark.mapRepeater, const Color(0xFF2563EB));
      expect(MeshbasePalette.dark.mapRoomServer, const Color(0xFF7C3AED));
      expect(MeshbasePalette.dark.mapSensor, const Color(0xFF0F766E));
      expect(MeshbasePalette.dark.shadow, const Color(0xFF0E0F11));
      expect(MeshbasePalette.dark.tones, MeshbaseTone.darkPalette);

      final theme = MeshbaseTheme.dark();
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, MeshbasePalette.dark.ground);
      expect(theme.colorScheme.primary, MeshbasePalette.dark.accent);
      // Resolving through ThemeData yields the same token set, so the
      // context-aware widgets render the original dark values.
      _expectPaletteColors(MeshbasePalette.fromTheme(theme));
    });

    test(
      'chat fills follow every accent and wallpaper with readable metadata',
      () {
        for (final brightness in Brightness.values) {
          final curated = [
            for (final accent in MeshbaseAccent.values)
              MeshbasePalette.forAccent(brightness, accent),
          ];
          final dynamic = [
            for (final seed in [
              0xff000000,
              0xffffffff,
              0xffffcc00,
              0xff123abc,
              0xffff00ff,
            ])
              MeshbasePalette.fromTheme(
                MeshbaseTheme.wallpaper(brightness, seed),
              ),
          ];
          for (final group in [curated, dynamic]) {
            expect(
              group.map((p) => p.incomingBubble).toSet().length,
              group.map((p) => p.accent).toSet().length,
            );
            expect(
              group.map((p) => p.ownBubble).toSet().length,
              group.map((p) => p.accent).toSet().length,
            );
            for (final p in group) {
              expect(p.incomingBubble, isNot(p.ownBubble));
              _expectContrast(p.textPrimary, p.incomingBubble);
              _expectContrast(p.textSecondary, p.incomingBubble);
              _expectContrast(p.onOwnBubble, p.ownBubble);
              _expectContrast(
                Color.alphaBlend(p.onOwnBubbleMuted, p.ownBubble),
                p.ownBubble,
              );
              _expectContrast(p.onDangerContainer, p.dangerContainer);
            }
          }
        }
      },
    );

    test('light and dark accents meet contrast in every curated choice', () {
      final themeChoices = <(Brightness, ThemeData Function(MeshbaseAccent))>[
        (
          Brightness.dark,
          (MeshbaseAccent accent) => MeshbaseTheme.dark(accent: accent),
        ),
        (
          Brightness.light,
          (MeshbaseAccent accent) => MeshbaseTheme.light(accent: accent),
        ),
      ];
      for (final (brightness, build) in themeChoices) {
        for (final accent in MeshbaseAccent.values) {
          final theme = build(accent);
          final p = MeshbasePalette.fromTheme(theme);
          final label = '${brightness.name}/${accent.name}';
          final colors = MeshbaseAccentColors.of(accent);
          expect(p.brightness, brightness, reason: label);
          expect(
            p.accent,
            colors.accentFor(brightness),
            reason: '$label accent',
          );
          expect(
            p.accentContainer,
            colors.containerFor(brightness),
            reason: '$label accent container',
          );

          _expectContrast(
            p.textPrimary,
            p.ground,
            minimum: 7,
            reason: '$label textPrimary on ground',
          );
          for (final token in <(String, Color)>[
            ('surface', p.surface),
            ('surfaceRaised', p.surfaceRaised),
            ('surfaceHigh', p.surfaceHigh),
          ]) {
            _expectContrast(
              p.textPrimary,
              token.$2,
              reason: '$label textPrimary on ${token.$1}',
            );
            _expectContrast(
              p.textSecondary,
              token.$2,
              reason: '$label textSecondary on ${token.$1}',
            );
          }
          for (final token in <(String, Color)>[
            ('ground', p.ground),
            ('surface', p.surface),
            ('surfaceRaised', p.surfaceRaised),
          ]) {
            _expectContrast(
              p.accent,
              token.$2,
              reason: '$label accent on ${token.$1}',
            );
            _expectContrast(
              p.danger,
              token.$2,
              reason: '$label danger on ${token.$1}',
            );
            _expectContrast(
              p.warning,
              token.$2,
              reason: '$label warning on ${token.$1}',
            );
          }
          _expectContrast(
            p.onAccent,
            p.accent,
            reason: '$label onAccent on accent',
          );
          _expectContrast(
            p.onAccentContainer,
            p.accentContainer,
            reason: '$label onAccentContainer on accentContainer',
          );
          _expectContrast(
            p.onDanger,
            p.danger,
            reason: '$label onDanger on danger',
          );
          _expectContrast(
            p.onDangerContainer,
            p.dangerContainer,
            reason: '$label onDangerContainer on dangerContainer',
          );
          _expectContrast(
            p.warning,
            p.warningContainer,
            reason: '$label warning on warningContainer',
          );
          _expectContrast(
            p.onOwnBubble,
            p.ownBubble,
            reason: '$label onOwnBubble on ownBubble',
          );
          final muted = Color.alphaBlend(p.onOwnBubbleMuted, p.ownBubble);
          _expectContrast(
            muted,
            p.ownBubble,
            reason: '$label muted metadata on ownBubble',
          );
          for (var i = 0; i < p.tones.length; i++) {
            final tone = p.tones[i];
            _expectContrast(
              tone.foreground,
              tone.background,
              reason: '$label tone $i foreground on its background',
            );
            _expectContrast(
              tone.foreground,
              p.ground,
              reason: '$label tone $i foreground on ground',
            );
            _expectContrast(
              tone.foreground,
              p.surface,
              reason: '$label tone $i foreground on surface',
            );
          }
          if (brightness == Brightness.light) {
            // Light map markers pair their pastel fill with the dark
            // textPrimary icon, mirroring the dark theme's white-on-colour.
            for (final fill in <Color>[
              p.mapChat,
              p.mapRepeater,
              p.mapRoomServer,
              p.mapSensor,
            ]) {
              _expectContrast(
                p.textPrimary,
                fill,
                minimum: 4.5,
                reason: '$label map marker icon on fill',
              );
            }
          }
        }
      }
    });

    test('light and dark tones differ between the two palettes', () {
      expect(MeshbasePalette.light.ground, isNot(MeshbasePalette.dark.ground));
      expect(
        MeshbasePalette.light.textPrimary,
        isNot(MeshbasePalette.dark.textPrimary),
      );
      expect(
        MeshbasePalette.light.tones[0].background,
        isNot(MeshbasePalette.dark.tones[0].background),
      );
    });
  });

  group('theme persistence', () {
    test('store defaults, stores and tolerates unknown values', () async {
      final opened = await _openStore();
      final store = opened.store;
      expect(await store.loadThemeMode(), AppThemeMode.dark);
      expect(await store.loadAccent(), MeshbaseAccent.green);

      await store.saveThemeMode(AppThemeMode.light);
      await store.saveAccent(MeshbaseAccent.violet);
      expect(await store.loadThemeMode(), AppThemeMode.light);
      expect(await store.loadAccent(), MeshbaseAccent.violet);

      await opened.db.insert('meta', <String, Object?>{
        'key': 'themeMode',
        'value': 'sepia',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await opened.db.insert('meta', <String, Object?>{
        'key': 'themeAccent',
        'value': 'chartreuse',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      expect(await store.loadThemeMode(), AppThemeMode.dark);
      expect(await store.loadAccent(), MeshbaseAccent.green);
      await store.close();
    });

    test(
      'controller persists through the store and restore without a radio',
      () async {
        final opened = await _openStore();
        final store = opened.store;
        final model = AppModel();
        final controller = RadioController(model, store: store);

        expect(model.themeMode, AppThemeMode.dark);
        expect(model.accent, MeshbaseAccent.green);
        await controller.setThemeMode(AppThemeMode.system);
        await controller.setAccent(MeshbaseAccent.amber);
        expect(model.themeMode, AppThemeMode.system);
        expect(model.accent, MeshbaseAccent.amber);

        final restored = AppModel();
        final restoredController = RadioController(restored, store: store);
        expect(await restoredController.restore(), isFalse);
        expect(restored.device, isNull);
        expect(restored.themeMode, AppThemeMode.system);
        expect(restored.accent, MeshbaseAccent.amber);
        await store.close();
      },
    );
  });

  testWidgets('app shell follows the model theme mode and accent', (
    tester,
  ) async {
    final model = testModel();
    await tester.pumpWidget(MeshbaseApp(model: model));
    await tester.pumpAndSettle();

    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(app.theme?.brightness, Brightness.light);
    expect(app.darkTheme?.brightness, Brightness.dark);

    model.setThemeMode(AppThemeMode.light);
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.light);
    expect(app.theme?.brightness, Brightness.light);
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first))
          .scaffoldBackgroundColor,
      MeshbasePalette.light.ground,
    );

    model.setThemeMode(AppThemeMode.system);
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.system);

    model.setAccent(MeshbaseAccent.blue);
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.darkTheme?.colorScheme.primary,
      MeshbaseAccentColors.of(MeshbaseAccent.blue).darkAccent,
    );
    expect(
      app.theme?.colorScheme.primary,
      MeshbaseAccentColors.of(MeshbaseAccent.blue).lightAccent,
    );
  });

  testWidgets(
    'Settings Appearance offers Dark default, Light, System and swatches',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final opened = await _openStore();
      final store = opened.store;
      final model = testModel();
      final controller = RadioController(model, store: store);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: SettingsPage(model: model, controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();

      expect(find.text(strings.themeLabel), findsOneWidget);
      expect(find.text(strings.accentLabel), findsOneWidget);
      for (final mode in AppThemeMode.values) {
        expect(
          find.byKey(ValueKey<String>('theme-mode-${mode.storageKey}')),
          findsOneWidget,
        );
      }
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey<String>('theme-mode-dark')),
            )
            .selected,
        isTrue,
      );
      expect(
        find.byKey(const ValueKey<String>('theme-accent-green')),
        findsOneWidget,
      );

      // The blue swatch previews the dark variant while the app is dark.
      final blueSwatch = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('theme-accent-blue')),
          matching: find.byType(Container),
        ),
      );
      expect(
        (blueSwatch.decoration! as BoxDecoration).color,
        MeshbaseAccentColors.of(MeshbaseAccent.blue).darkAccent,
      );

      await tester.tap(find.byKey(const ValueKey<String>('theme-mode-light')));
      await tester.pump();
      expect(model.themeMode, AppThemeMode.light);
      await tester.runAsync(() async {
        for (
          var attempt = 0;
          attempt < 50 && await store.loadThemeMode() != AppThemeMode.light;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(await store.loadThemeMode(), AppThemeMode.light);

      await tester.tap(find.byKey(const ValueKey<String>('theme-accent-blue')));
      await tester.pump();
      expect(model.accent, MeshbaseAccent.blue);
      await tester.runAsync(() async {
        for (
          var attempt = 0;
          attempt < 50 && await store.loadAccent() != MeshbaseAccent.blue;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(await store.loadAccent(), MeshbaseAccent.blue);

      await tester.tap(find.byKey(const ValueKey<String>('theme-mode-system')));
      await tester.pump();
      expect(model.themeMode, AppThemeMode.system);
      await store.close();
    },
  );

  for (final (mode, dark) in <(AppThemeMode, bool)>[
    (AppThemeMode.dark, true),
    (AppThemeMode.light, false),
  ]) {
    for (final accent in MeshbaseAccent.values) {
      testWidgets(
        '${mode.name}/${accent.name} swatch tick, checkbox and reorder handles use the active tokens',
        (tester) async {
          tester.view.physicalSize = const Size(480, 1800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final model = testModel()
            ..setThemeMode(mode)
            ..setAccent(accent);
          final theme = dark
              ? MeshbaseTheme.dark(accent: accent)
              : MeshbaseTheme.light(accent: accent);
          final palette = MeshbasePalette.fromTheme(theme);
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: SettingsPage(model: model),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(strings.appTab));
          await tester.pumpAndSettle();
          final swatch = find.byKey(
            ValueKey<String>('theme-accent-${accent.storageKey}'),
          );
          final tick = tester.widget<Icon>(
            find.descendant(of: swatch, matching: find.byIcon(Icons.check)),
          );
          expect(tick.color, palette.onAccent);
          expect(
            _contrast(tick.color!, palette.accent),
            greaterThanOrEqualTo(4.5),
          );
          final checkbox = tester.widget<Checkbox>(
            find.byKey(const ValueKey<String>('toolbar-toggle-bluetooth')),
          );
          expect(checkbox.value, isTrue);
          expect(
            theme.checkboxTheme.fillColor?.resolve(<WidgetState>{
              WidgetState.selected,
            }),
            palette.accent,
          );
          expect(
            theme.checkboxTheme.checkColor?.resolve(<WidgetState>{
              WidgetState.selected,
            }),
            palette.onAccent,
          );
          final handle = tester.widget<Icon>(
            find.byKey(const ValueKey<String>('toolbar-handle-bluetooth')),
          );
          expect(handle.color, palette.accent);
          expect(
            _contrast(handle.color!, palette.surface),
            greaterThanOrEqualTo(3),
          );
        },
      );
    }
  }

  testWidgets('light theme renders shared widgets, dialog and QR tile', (
    tester,
  ) async {
    const palette = MeshbasePalette.light;
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.light(),
        home: Builder(
          builder: (BuildContext context) {
            captured = context;
            return Scaffold(
              body: ListView(
                children: <Widget>[
                  const SectionHeader('Section'),
                  const MeshCard(
                    children: <Widget>[
                      ValueRow(label: 'Label', value: 'Value'),
                      StatusBanner(text: 'Neutral'),
                      StatusBanner(text: 'Warning', tone: BannerTone.warning),
                      StatusBanner(text: 'Danger', tone: BannerTone.danger),
                    ],
                  ),
                  const MeshAvatar(seed: 'anna'),
                  const MeshChip(label: 'chip'),
                  const EmptyState(icon: Icons.info_outline, title: 'Empty'),
                  const ContactQrImage(
                    data: 'meshcore://test',
                    semanticsLabel: 'QR',
                  ),
                  FilledButton(onPressed: () {}, child: const Text('Action')),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final theme = Theme.of(captured);
    expect(theme.brightness, Brightness.light);
    expect(captured.palette.ground, palette.ground);
    expect(captured.palette.surface, palette.surface);
    expect(theme.scaffoldBackgroundColor, palette.ground);
    expect(theme.colorScheme.primary, palette.accent);

    final cardMaterial = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(MeshCard),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(cardMaterial.color, palette.surface);

    final section = tester.widget<Text>(find.text('Section'));
    expect(section.style?.color, palette.textSecondary);
    final neutral = tester.widget<Text>(find.text('Neutral'));
    expect(neutral.style?.color, palette.textSecondary);
    final warning = tester.widget<Text>(find.text('Warning'));
    expect(warning.style?.color, palette.warning);
    final danger = tester.widget<Text>(find.text('Danger'));
    expect(danger.style?.color, palette.onDangerContainer);

    final avatar = tester.widget<Container>(
      find.descendant(
        of: find.byType(MeshAvatar),
        matching: find.byType(Container),
      ),
    );
    final tone = palette.toneFor('anna');
    expect((avatar.decoration! as BoxDecoration).color, tone.background);
    final avatarText = tester.widget<Text>(
      find.descendant(of: find.byType(MeshAvatar), matching: find.byType(Text)),
    );
    expect(avatarText.style?.color, tone.foreground);

    // QR is always dark-on-white regardless of the active theme.
    final qrTile = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(ContactQrImage),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((qrTile.decoration! as BoxDecoration).color, qrTileColor);
    expect(qrTileColor, const Color(0xFFFFFFFF));

    unawaited(
      showDialog<void>(
        context: captured,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text('Dialog title'),
          content: const Text('Dialog body'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.closeAction),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    final dialogTheme = Theme.of(tester.element(find.byType(AlertDialog)));
    expect(dialogTheme.dialogTheme.backgroundColor, palette.surfaceRaised);
    final dialogMaterial = tester.widget<Material>(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first,
    );
    expect(dialogMaterial.color, palette.surfaceRaised);
    expect(dialogTheme.dialogTheme.titleTextStyle?.color, palette.textPrimary);
    await tester.tap(find.text(strings.closeAction));
    await tester.pumpAndSettle();
  });

  testWidgets('map uses the dark tile filter only in dark theme', (
    tester,
  ) async {
    final model = testModel();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.light(),
        home: MapPage(model: model, tileProvider: FakeMapTileProvider()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ColorFiltered), findsNothing);
    final marker = tester.widget<Container>(
      find.byKey(const ValueKey<String>('map-marker-north-repeater')),
    );
    expect(
      (marker.decoration! as BoxDecoration).color,
      MeshbasePalette.light.mapRepeater,
    );
    final icon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('map-marker-north-repeater')),
        matching: find.byType(Icon),
      ),
    );
    expect(icon.color, MeshbasePalette.light.textPrimary);

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: MapPage(model: model, tileProvider: FakeMapTileProvider()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ColorFiltered), findsOneWidget);
  });

  testWidgets(
    'light channel sender labels use the active light tone with contrast',
    (tester) async {
      const palette = MeshbasePalette.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: ChatThreadPage(
            threadKey: 'channel:public',
            title: 'Public',
            isChannel: true,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'sender-1',
                text: 'hello mesh',
                isOutbound: false,
                senderName: 'anna',
                time: DateTime(2026, 1, 1, 14, 3),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final label = tester.widget<Text>(find.text('anna'));
      final color = label.style?.color;
      expect(color, palette.toneFor('anna').foreground);
      expect(_contrast(color!, palette.ground), greaterThanOrEqualTo(4.5));
      expect(_contrast(color, palette.surface), greaterThanOrEqualTo(4.5));
    },
  );
}
