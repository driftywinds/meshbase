import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/app.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/unread_count_badge.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/notifications.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/thread_route.dart';

import 'fixtures.dart';
import 'map_helpers.dart';

void main() {
  group('application shell', () {
    testWidgets('starts on Chats with four destinations and live content', (
      tester,
    ) async {
      await tester.pumpWidget(MeshbaseApp(model: testModel()));

      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.text('Public'), findsOneWidget);
      expect(find.text('MC C'), findsOneWidget);
    });

    testWidgets('the Chats destination badge shares the capped unread label', (
      tester,
    ) async {
      final model = testModel();
      for (var i = 0; i < 150; i++) {
        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'nav-unread-$i',
            text: 'hello',
            isOutbound: false,
            time: DateTime.now(),
          ),
          unread: true,
        );
      }
      expect(model.unreadFor('contact:mc-c'), 150);
      await tester.pumpWidget(MeshbaseApp(model: model));
      await tester.pumpAndSettle();

      final Finder navigation = find.byType(NavigationBar);
      expect(navigation, findsOneWidget);
      final Finder navLabel = find.descendant(
        of: navigation,
        matching: find.text('99+'),
      );
      expect(navLabel, findsOneWidget);
      expect(
        find.descendant(of: navigation, matching: find.text('150')),
        findsNothing,
      );
      expect(
        find.descendant(of: navigation, matching: find.byType(Badge)),
        findsOneWidget,
      );

      // The navigation badge and the chat-list pill render the same capped
      // label through the same formatter and text style.
      expect(formatUnreadCount(150), '99+');
      final Text navText = tester.widget<Text>(navLabel);
      final Finder listLabel = find.descendant(
        of: find.byType(UnreadCountBadge),
        matching: find.text('99+'),
      );
      expect(listLabel, findsOneWidget);
      final Text listText = tester.widget<Text>(listLabel);
      expect(navText.data, formatUnreadCount(150));
      expect(navText.style, isNotNull);
      expect(navText.style, listText.style);
      expect(navText.style?.fontWeight, FontWeight.bold);
      expect(navText.style?.height, 1.0);
      expect(navText.textAlign, TextAlign.center);
      expect(navText.textHeightBehavior?.applyHeightToFirstAscent, isFalse);
      expect(navText.textHeightBehavior?.applyHeightToLastDescent, isFalse);
      // The M3 badge centres the label's own glyph-height box.
      final Finder navBadge = find.descendant(
        of: navigation,
        matching: find.byType(Badge),
      );
      expect(
        tester.getSize(navLabel).height,
        lessThan(tester.getSize(navBadge).height),
      );
    });

    testWidgets('each destination swaps the body', (tester) async {
      await tester.pumpWidget(MeshbaseApp(model: testModel()));

      await tester.tap(find.text(Strings.tabContacts));
      await tester.pumpAndSettle();
      expect(find.text('Anne'), findsOneWidget);

      await tester.tap(find.text(Strings.tabSettings));
      await tester.pumpAndSettle();
      expect(find.text(Strings.appTab), findsOneWidget);
      expect(find.text(Strings.meshCoreTab), findsOneWidget);
    });

    testWidgets('the map tab lazily loads the OSM base map', (tester) async {
      final tiles = FakeMapTileProvider();
      await tester.pumpWidget(MeshbaseApp(mapTileProvider: tiles));
      expect(tiles.requests, 0);

      await tester.tap(find.text(Strings.tabMap));
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text(Strings.mapAttribution), findsOneWidget);
      expect(tiles.requests, greaterThan(0));
      expect(find.text(Strings.mapEmptyTitle), findsOneWidget);
    });

    testWidgets('the interface defaults to the original dark theme', (
      tester,
    ) async {
      await tester.pumpWidget(const MeshbaseApp());

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);
      expect(app.darkTheme?.brightness, Brightness.dark);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first))
            .scaffoldBackgroundColor,
        MeshbasePalette.dark.ground,
      );
    });

    testWidgets('backgrounding and resuming updates the app-active state', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(MeshbaseApp(model: model));
      expect(model.appActive, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(model.appActive, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(model.appActive, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(model.appActive, isTrue);
    });

    testWidgets(
      'a thread covered by another page no longer counts as the open thread, '
      'so new messages become unread',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final model = testModel();
        await tester.pumpWidget(MeshbaseApp(model: model));

        await tester.tap(find.text('MC C'));
        await tester.pumpAndSettle();
        expect(model.activeThread, 'contact:mc-c');
        expect(model.unreadFor('contact:mc-c'), 0);

        // Any opaque page pushed over the chat covers it. The overflow sheet
        // on the thread cannot be used here (its previews lack a Navigator
        // route), so push a plain page on the app's own navigator, the way
        // contact details are pushed from the thread title.
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (BuildContext context) =>
                  const Scaffold(body: Center(child: Text('covering page'))),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('covering page'), findsOneWidget);
        expect(model.activeThread, isNull);

        model.addMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'behind-1',
            text: 'arrived behind contact details',
            isOutbound: false,
            time: DateTime.now(),
          ),
          unread: true,
        );
        await tester.pump();
        expect(model.unreadFor('contact:mc-c'), 1);

        // Popping the covering page uncovers the thread again.
        navigator.pop();
        await tester.pumpAndSettle();
        expect(find.text('covering page'), findsNothing);
        expect(model.activeThread, 'contact:mc-c');
      },
    );

    testWidgets('a dialog over the open thread leaves it the active thread', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      await tester.pumpWidget(MeshbaseApp(model: model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      expect(model.activeThread, 'contact:mc-c');

      // The overflow menu is a non-opaque route; the thread stays visible.
      await tester.tap(find.byTooltip(Strings.moreTooltip));
      await tester.pumpAndSettle();
      expect(model.activeThread, 'contact:mc-c');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(model.activeThread, 'contact:mc-c');
    });

    testWidgets(
      'a notification tap for a thread that does not exist is ignored',
      (tester) async {
        final model = testModel();
        await tester.pumpWidget(MeshbaseApp(model: model));
        await tester.pumpAndSettle();

        // Keys an exported intent or a stale notification could carry: an
        // unknown channel/contact key, a forged key, and other strings.
        for (final bad in <String>[
          'channel:no-such-slot',
          'contact:not-a-contact',
          'channel:',
          'contact:',
          'bogus:key',
          'raw-key-text',
          '',
          'public',
        ]) {
          await _tapNotification(tester, bad);
          // The app schedules the navigation for the next frame; run it and
          // settle any transition so a wrong navigation would be visible.
          tester.binding.scheduleFrame();
          await tester.pump();
          await tester.pumpAndSettle();
          // Nothing navigated: the raw key is not a title, and no thread was
          // opened for it.
          expect(find.text('raw-key-text'), findsNothing);
          expect(find.text('bogus:key'), findsNothing);
          expect(find.text(bad), findsNothing);
          expect(model.activeThread, isNull);
          expect(find.byType(ThreadRoute), findsNothing);
        }

        // A tap for a thread that does exist still opens it.
        await _tapNotification(tester, 'contact:mc-c');
        tester.binding.scheduleFrame();
        await tester.pump();
        await tester.pumpAndSettle();
        expect(model.activeThread, 'contact:mc-c');
        expect(find.text('MC C'), findsWidgets);
      },
    );
  });

  testWidgets(
    'a thread is active again after popping a page only when the uncovered '
    'thread is current and no dialog/sheet sits above it',
    (tester) async {
      tester.view.physicalSize = const Size(900, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      await tester.pumpWidget(MeshbaseApp(model: model));

      // Open a thread T, then an opaque page P over it.
      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: Builder(
                  builder: (BuildContext pageContext) => TextButton(
                    onPressed: () {
                      showDialog<void>(
                        context: pageContext,
                        builder: (BuildContext dialogContext) =>
                            const AlertDialog(content: Text('overlay dialog')),
                      );
                    },
                    child: const Text('open dialog'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(model.activeThread, isNull);

      // A non-opaque dialog D over P, then pop P while D is still presented:
      // the didPopNext for T fires while D remains on top.
      await tester.tap(find.text('open dialog'));
      await tester.pumpAndSettle();
      expect(find.text('overlay dialog'), findsOneWidget);
      final popped = navigator.maybePop();
      // Let the pop transition finish on its first frame, before the dialog
      // closes on the next route's animation: the thread's didPopNext fires
      // while the dialog is still covering it.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(await popped, true);
      expect(find.text('overlay dialog'), findsOneWidget);
      expect(model.activeThread, isNull);
      await tester.pumpAndSettle();
      expect(find.text('overlay dialog'), findsNothing);

      // An inbound message for T must count as unread and notify.
      model.addMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'covered-1',
          text: 'still covered by the dialog',
          isOutbound: false,
          time: DateTime.now(),
        ),
        unread: true,
      );
      await tester.pump();
      expect(model.unreadFor('contact:mc-c'), 1);

      // Closing D uncovers T, which becomes current and active again.
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('overlay dialog'), findsNothing);
      expect(model.activeThread, 'contact:mc-c');
    },
  );
}

/// Simulates the native `notificationTap` call on the notifications channel,
/// the same path an Android notification tap takes.
Future<void> _tapNotification(WidgetTester tester, String threadKey) async {
  final binding = tester.binding;
  await binding.defaultBinaryMessenger.handlePlatformMessage(
    ChatNotifications.channel.name,
    const StandardMethodCodec().encodeMethodCall(
      MethodCall('notificationTap', <String, String>{'threadKey': threadKey}),
    ),
    (_) {},
  );
}
