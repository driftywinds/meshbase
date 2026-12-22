import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/manual_help.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chats_page.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshbase/features/map/map_tiles.dart';
import 'package:meshbase/features/settings/settings_page.dart';

import 'fixtures.dart';

void main() {
  const channel = MethodChannel('com.dw.meshbase/manual');
  test('manual paths are fixed public pages with no query or fragment', () {
    final paths = ManualTopic.values.map((topic) => topic.path).toSet();
    expect(paths, hasLength(ManualTopic.values.length));
    for (final path in paths) {
      expect(path, matches(RegExp(r'^/([a-z-]+/[a-z-]+/)?$')));
    }
  });

  testWidgets(
    'overflow help follows the active screen without a connected radio',
    (tester) async {
      final model = testModel();
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'open');
        calls.add(call.arguments as String);
        return true;
      });
      Future<void> show(Widget page) async {
        await tester.pumpWidget(
          MaterialApp(theme: MeshbaseTheme.dark(), home: page),
        );
        await tester.pumpAndSettle();
      }

      Future<void> help() async {
        await tester.tap(find.byTooltip(strings.advertActionsTooltip));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.userManual).hitTestable().last);
        await tester.pumpAndSettle();
      }

      await show(ChatsPage(model: model));
      expect(calls, isEmpty);
      await help();
      await show(ContactsPage(model: model));
      await help();
      await show(SettingsPage(model: model));
      await help();
      await tester.tap(find.text(strings.appTab));
      await tester.pumpAndSettle();
      await help();
      await tester.scrollUntilVisible(
        find.text(strings.userManual),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.userManual));
      await tester.pumpAndSettle();
      expect(calls, [
        '/chats/inbox/',
        '/contacts/add/',
        '/radio/tuning/',
        '/settings/appearance/',
        '/',
      ]);
    },
  );

  testWidgets('browser failure offers the exact public link for copying', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: const Scaffold(body: ManualHelpButton(ManualTopic.offline)),
      ),
    );
    await tester.tap(find.byTooltip(strings.userManual));
    await tester.pumpAndSettle();
    expect(find.text(strings.manualUnavailable), findsOneWidget);
    expect(copied, isNull);
    await tester.tap(find.text(strings.manualCopyLink));
    await tester.pumpAndSettle();
    expect(copied, 'https://meshbase.drifty.win/maps/offline-maps/');
  });

  testWidgets('the map credit opens the fixed OpenStreetMap page', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    var opens = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return opens;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: const Scaffold(body: Builder(builder: buildMapAttribution)),
      ),
    );
    await tester.tap(find.text(strings.mapAttribution));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'openMapCopyright');
    expect(calls.single.arguments, isNull);
    expect(find.byType(SnackBar), findsNothing);

    opens = false;
    await tester.tap(find.text(strings.mapAttribution));
    await tester.pumpAndSettle();
    expect(find.text(strings.manualCopyLink), findsOneWidget);
  });
}
