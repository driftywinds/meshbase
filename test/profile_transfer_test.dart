import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/notifications.dart';
import 'package:meshbase/core/profile_link.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/tuning_profile.dart';
import 'package:meshbase/features/settings/profile_transfer.dart';
import 'package:meshbase/features/settings/radio_settings_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'test_fonts.dart';

void main() {
  sqfliteFfiInit();
  setUpAll(loadRobotoForTests);
  const target = TuningProfile(867200, 62500, 8, 5, false);
  testWidgets(
    'built-in India matches the radio even alongside a saved namesake',
    (tester) async {
      final model = testModel();
      final radio = RadioController(model, store: _Store());
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: RadioSettingsPage(controller: radio),
        ),
      );
      await tester.tap(find.text('Tuning profiles'));
      await tester.pumpAndSettle();
      final builtIn = find.widgetWithText(ListTile, 'India (Meshbase)').first;
      await tester.ensureVisible(builtIn);
      await tester.tap(builtIn);
      await tester.pumpAndSettle();
      expect(find.text('Already using these settings'), findsOneWidget);
      expect(find.text('Apply India (Meshbase)?'), findsNothing);
    },
  );
  testWidgets(
    'profile row wraps at phone width and shares without applying or deleting',
    (tester) async {
      tester.view.physicalSize = const Size(320, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final messenger = tester.binding.defaultBinaryMessenger;
      String? sent;
      messenger.setMockMethodCallHandler(ChatNotifications.channel, (
        call,
      ) async {
        expect(call.method, 'shareProfile');
        sent = call.arguments['link'] as String;
        return true;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(ChatNotifications.channel, null),
      );
      final link = ProfileLink('W' * 60, target);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: ListView(
                children: [
                  ProfileRow(
                    link: link,
                    apply: () => fail('applied'),
                    remove: () => fail('deleted'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text(link.name), findsOneWidget);
      expect(find.text(target.summary), findsOneWidget);
      expect(tester.takeException(), isNull);
      final share = find.byTooltip('Share profile');
      final remove = find.byTooltip('Delete profile');
      expect(tester.getCenter(share).dy, tester.getCenter(remove).dy);
      expect(tester.getCenter(share).dx, lessThan(tester.getCenter(remove).dx));
      await tester.tap(share);
      await tester.pumpAndSettle();
      expect(sent, link.encoded);
    },
  );

  testWidgets(
    'invalid paste blocks save and a validated preview never applies tuning',
    (tester) async {
      final model = testModel();
      final original = model.device!;
      final db = (await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        await AppStore.createSchema(db);
        return db;
      }))!;
      final store = AppStore(db);
      addTearDown(store.close);
      final radio = RadioController(model, store: store);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: ProfileImportPage(radio: radio, link: 'broken'),
        ),
      );
      expect(find.text('Invalid or unsupported tuning link.'), findsOneWidget);
      expect(find.text('Save profile'), findsNothing);
      await tester.enterText(
        find.byType(TextField).first,
        const ProfileLink('Trip', target).encoded,
      );
      await tester.pumpAndSettle();
      expect(find.text('Shared tuning'), findsOneWidget);
      expect(
        (await tester.runAsync(
          () => store.profiles.load(original.publicKeyHex),
        ))!,
        isEmpty,
      );
      await tester.ensureVisible(find.text('Save profile'));
      expect(
        tester
                .getTopLeft(find.widgetWithText(FilledButton, 'Save profile'))
                .dy -
            tester.getBottomLeft(find.byType(TextField).last).dy,
        greaterThanOrEqualTo(16),
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Save profile'));
        for (var i = 0; i < 100; i++) {
          if ((await store.profiles.load(original.publicKeyHex)).isNotEmpty)
            break;
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      await tester.pumpAndSettle();
      final loaded = await tester.runAsync(
        () => store.profiles.load(original.publicKeyHex),
      );
      expect(loaded!['Trip']?.encoded, target.encoded);
      expect(model.device, same(original));
    },
  );
}

class _Store extends Fake implements AppStore {
  @override
  final profiles = _Profiles();
}

class _Profiles extends Fake implements RadioProfiles {
  @override
  Future<Map<String, TuningProfile>> load(String owner) async => const {
    'India (Meshbase)': TuningProfile(867200, 62500, 8, 5, false),
  };
}
