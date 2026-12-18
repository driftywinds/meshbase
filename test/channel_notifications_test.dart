import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/channel_notifications.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'radio_controller_test.dart' show scriptedTransport;

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openChannelInfo(WidgetTester tester) async {
  await tester.tap(find.byTooltip(Strings.moreTooltip));
  await tester.pumpAndSettle();
  await tester.tap(find.text(Strings.channelInfo));
  await tester.pumpAndSettle();
}

Future<void> _setMutedMenu(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip(Strings.moreTooltip));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

ChoiceChip _chip(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));

Future<Database> _memoryDb() => databaseFactoryFfi.openDatabase(
  inMemoryDatabasePath,
  options: OpenDatabaseOptions(
    version: AppStore.schemaVersion,
    onCreate: (Database db, int version) => AppStore.createSchema(db),
  ),
);

void main() {
  sqfliteFfiInit();

  group('model', () {
    test('defaults to All and keeps the mute set in sync', () {
      final model = AppModel();
      const key = 'channel:0';
      expect(model.notificationModeFor(key), ChannelNotificationMode.all);
      expect(model.isMuted(key), isFalse);
      expect(model.mentionsOnlyThreads, isEmpty);

      var changes = 0;
      void onChange() => changes++;
      model.addListener(onChange);

      model.setNotificationMode(key, ChannelNotificationMode.mentionsOnly);
      expect(
        model.notificationModeFor(key),
        ChannelNotificationMode.mentionsOnly,
      );
      expect(model.isMuted(key), isFalse);
      expect(model.mentionsOnlyThreads, <String>{key});
      expect(changes, 1);

      model.setNotificationMode(key, ChannelNotificationMode.muted);
      expect(model.notificationModeFor(key), ChannelNotificationMode.muted);
      expect(model.isMuted(key), isTrue);
      expect(model.mentionsOnlyThreads, isEmpty);
      expect(changes, 2);

      // Selecting the same mode again is not a change.
      model.setNotificationMode(key, ChannelNotificationMode.muted);
      expect(changes, 2);

      model.setNotificationMode(key, ChannelNotificationMode.all);
      expect(model.notificationModeFor(key), ChannelNotificationMode.all);
      expect(model.isMuted(key), isFalse);
      expect(model.mentionsOnlyThreads, isEmpty);

      // The existing Mute/Unmute path still means All <-> Muted and drops a
      // stale Mentions only entry.
      model.setNotificationMode(key, ChannelNotificationMode.mentionsOnly);
      model.setMuted(key, true);
      expect(model.notificationModeFor(key), ChannelNotificationMode.muted);
      expect(model.isMuted(key), isTrue);
      expect(model.mentionsOnlyThreads, isEmpty);
      model.setMuted(key, false);
      expect(model.notificationModeFor(key), ChannelNotificationMode.all);
      expect(model.isMuted(key), isFalse);

      model.removeListener(onChange);
    });

    test('muted wins if both persisted sets contain the same key', () {
      final model = AppModel();
      model.replaceMuted(<String>{'channel:0'});
      model.replaceMentionsOnly(<String>{'channel:0', 'channel:1'});
      expect(
        model.notificationModeFor('channel:0'),
        ChannelNotificationMode.muted,
      );
      expect(
        model.notificationModeFor('channel:1'),
        ChannelNotificationMode.mentionsOnly,
      );
      expect(
        model.notificationModeFor('channel:2'),
        ChannelNotificationMode.all,
      );
      // Reconciliation drops the overlapping mentions-only entry at load.
      expect(model.mentionsOnlyThreads, <String>{'channel:1'});

      model.replaceMentionsOnly(const <String>[]);
      model.replaceMuted(const <String>[]);
      expect(
        model.notificationModeFor('channel:0'),
        ChannelNotificationMode.all,
      );
    });

    test('unmute from a stale both-keys state returns to All', () {
      final model = AppModel();
      model.replaceMuted(<String>{'channel:0'});
      model.replaceMentionsOnly(<String>{'channel:0'});
      expect(
        model.notificationModeFor('channel:0'),
        ChannelNotificationMode.muted,
      );
      model.setMuted('channel:0', false);
      expect(
        model.notificationModeFor('channel:0'),
        ChannelNotificationMode.all,
      );
      expect(model.isMuted('channel:0'), isFalse);
      expect(model.mentionsOnlyThreads, isEmpty);
    });
  });

  group('persistence', () {
    test('round trips and tolerates a corrupt mentions-only value', () async {
      final db = await _memoryDb();
      final store = AppStore(db);
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await store.saveMentionsOnlyThreads(<String>{'channel:2', 'channel:0'});
      expect(await store.loadMentionsOnlyThreads(), <String>{
        'channel:0',
        'channel:2',
      });
      await db.insert('meta', <String, Object?>{
        'key': 'mentionsOnlyThreads',
        'value': 'not json',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await db.insert('meta', <String, Object?>{
        'key': 'mentionsOnlyThreads',
        'value': '{"channel:0": true}',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await store.close();
    });

    test(
      'controller persists modes and loads them on attach and restore',
      () async {
        final db = await _memoryDb();
        final store = AppStore(db);
        final controller = RadioController(AppModel(), store: store);
        const key = 'channel:0';

        await controller.setThreadNotificationMode(
          key,
          ChannelNotificationMode.mentionsOnly,
        );
        expect(
          controller.model.notificationModeFor(key),
          ChannelNotificationMode.mentionsOnly,
        );
        expect(await store.loadMentionsOnlyThreads(), <String>{key});
        expect(await store.loadMutedThreads(), isEmpty);

        final attachedModel = AppModel();
        final attached = RadioController(attachedModel, store: store);
        await attached.attach(scriptedTransport());
        expect(
          attachedModel.notificationModeFor(key),
          ChannelNotificationMode.mentionsOnly,
        );
        expect(attachedModel.isMuted(key), isFalse);
        await attached.disconnect();

        final restoredModel = AppModel();
        final restored = RadioController(restoredModel, store: store);
        expect(await restored.restore(), isTrue);
        expect(
          restoredModel.notificationModeFor(key),
          ChannelNotificationMode.mentionsOnly,
        );

        await controller.setThreadNotificationMode(
          key,
          ChannelNotificationMode.muted,
        );
        expect(await store.loadMutedThreads(), <String>{key});
        expect(await store.loadMentionsOnlyThreads(), isEmpty);

        await controller.setThreadNotificationMode(
          key,
          ChannelNotificationMode.all,
        );
        expect(
          controller.model.notificationModeFor(key),
          ChannelNotificationMode.all,
        );
        expect(await store.loadMutedThreads(), isEmpty);
        expect(await store.loadMentionsOnlyThreads(), isEmpty);
        await store.close();
      },
    );

    test(
      'the existing mute writer keeps the mentions-only set coherent',
      () async {
        final db = await _memoryDb();
        final store = AppStore(db);
        final controller = RadioController(AppModel(), store: store);
        const key = 'channel:3';
        await controller.setThreadNotificationMode(
          key,
          ChannelNotificationMode.mentionsOnly,
        );
        await controller.setThreadMuted(key, true);
        expect(
          controller.model.notificationModeFor(key),
          ChannelNotificationMode.muted,
        );
        expect(await store.loadMutedThreads(), <String>{key});
        expect(await store.loadMentionsOnlyThreads(), isEmpty);
        await store.close();
      },
    );

    test(
      'an interrupted combined save rolls back both preference rows',
      () async {
        final db = await _memoryDb();
        final store = AppStore(db);
        const key = 'channel:0';
        await store.saveThreadNotificationState(
          mutedThreads: const <String>{},
          mentionsOnlyThreads: const <String>{key},
        );

        // Model a kill/disk failure between the two inserts: the second row
        // insert aborts. Sharing one transaction must roll the first row back.
        await db.execute(
          'CREATE TRIGGER fail_mentions_only BEFORE INSERT ON meta '
          "WHEN NEW.key = 'mentionsOnlyThreads' "
          "BEGIN SELECT RAISE(ABORT, 'simulated interrupted save'); END;",
        );
        await expectLater(
          store.saveThreadNotificationState(
            mutedThreads: const <String>{key},
            mentionsOnlyThreads: const <String>{},
          ),
          throwsA(isA<DatabaseException>()),
        );
        expect(await store.loadMutedThreads(), isEmpty);
        expect(await store.loadMentionsOnlyThreads(), <String>{key});

        await db.execute('DROP TRIGGER fail_mentions_only');
        await store.saveThreadNotificationState(
          mutedThreads: const <String>{key},
          mentionsOnlyThreads: const <String>{},
        );
        expect(await store.loadMutedThreads(), <String>{key});
        expect(await store.loadMentionsOnlyThreads(), isEmpty);
        await store.close();
      },
    );

    test(
      'stale both-keys data loads as Muted and unmute persists All',
      () async {
        final db = await _memoryDb();
        final store = AppStore(db);
        const key = 'channel:0';
        // Reproduce the old two-row writer being killed after it wrote the mute
        // but before it could clear the mentions-only row.
        await store.saveMutedThreads(<String>{key});
        await store.saveMentionsOnlyThreads(<String>{key});

        final model = AppModel();
        final controller = RadioController(model, store: store);
        await controller.attach(scriptedTransport());
        expect(model.notificationModeFor(key), ChannelNotificationMode.muted);
        expect(model.isMuted(key), isTrue);
        expect(model.mentionsOnlyThreads, isEmpty);

        // Unmute is All, not a stale Mentions only fallback.
        await controller.setThreadMuted(key, false);
        expect(model.notificationModeFor(key), ChannelNotificationMode.all);
        expect(model.isMuted(key), isFalse);
        expect(model.mentionsOnlyThreads, isEmpty);
        expect(await store.loadMutedThreads(), isEmpty);
        expect(await store.loadMentionsOnlyThreads(), isEmpty);
        await controller.disconnect();

        final reloadedModel = AppModel();
        final reloaded = RadioController(reloadedModel, store: store);
        expect(await reloaded.restore(), isTrue);
        expect(
          reloadedModel.notificationModeFor(key),
          ChannelNotificationMode.all,
        );
        await store.close();
      },
    );

    test('All, Mentions only and Muted each survive a fresh load', () async {
      final db = await _memoryDb();
      final store = AppStore(db);
      const key = 'channel:4';
      final controller = RadioController(AppModel(), store: store);

      Future<void> expectFreshLoad(ChannelNotificationMode expected) async {
        final model = AppModel();
        final fresh = RadioController(model, store: store);
        await fresh.attach(scriptedTransport());
        expect(model.notificationModeFor(key), expected);
        expect(model.isMuted(key), expected == ChannelNotificationMode.muted);
        expect(
          model.mentionsOnlyThreads,
          expected == ChannelNotificationMode.mentionsOnly
              ? <String>{key}
              : isEmpty,
        );
        await fresh.disconnect();
      }

      await expectFreshLoad(ChannelNotificationMode.all);

      await controller.setThreadNotificationMode(
        key,
        ChannelNotificationMode.mentionsOnly,
      );
      expect(await store.loadMutedThreads(), isEmpty);
      expect(await store.loadMentionsOnlyThreads(), <String>{key});
      await expectFreshLoad(ChannelNotificationMode.mentionsOnly);

      await controller.setThreadNotificationMode(
        key,
        ChannelNotificationMode.muted,
      );
      expect(await store.loadMutedThreads(), <String>{key});
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await expectFreshLoad(ChannelNotificationMode.muted);

      await controller.setThreadNotificationMode(
        key,
        ChannelNotificationMode.all,
      );
      expect(await store.loadMutedThreads(), isEmpty);
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await expectFreshLoad(ChannelNotificationMode.all);

      // Mentions only -> Muted directly must leave no stale mentions-only key.
      await controller.setThreadNotificationMode(
        key,
        ChannelNotificationMode.mentionsOnly,
      );
      await controller.setThreadNotificationMode(
        key,
        ChannelNotificationMode.muted,
      );
      expect(await store.loadMutedThreads(), <String>{key});
      expect(await store.loadMentionsOnlyThreads(), isEmpty);
      await expectFreshLoad(ChannelNotificationMode.muted);
      await store.close();
    });
  });

  group('channel info widget', () {
    testWidgets('offers All (default), Mentions only and Muted', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(
        _app(ThreadRoute(model: model, threadKey: 'channel:public')),
      );
      await tester.pumpAndSettle();
      await _openChannelInfo(tester);

      expect(find.text(Strings.channelNotificationsTitle), findsOneWidget);
      expect(find.text(Strings.channelNotificationsNote), findsOneWidget);
      expect(_chip(tester, Strings.notificationModeAll).selected, isTrue);
      expect(_chip(tester, Strings.notificationModeMentions).selected, isFalse);
      expect(_chip(tester, Strings.notificationModeMuted).selected, isFalse);

      await tester.tap(find.text(Strings.notificationModeMentions));
      await tester.pump();
      expect(
        model.notificationModeFor('channel:public'),
        ChannelNotificationMode.mentionsOnly,
      );
      expect(_chip(tester, Strings.notificationModeMentions).selected, isTrue);
      expect(_chip(tester, Strings.notificationModeAll).selected, isFalse);

      await tester.tap(find.text(Strings.notificationModeMuted));
      await tester.pump();
      expect(
        model.notificationModeFor('channel:public'),
        ChannelNotificationMode.muted,
      );
      expect(model.isMuted('channel:public'), isTrue);
      expect(_chip(tester, Strings.notificationModeMuted).selected, isTrue);

      await tester.tap(find.text(Strings.notificationModeAll));
      await tester.pump();
      expect(
        model.notificationModeFor('channel:public'),
        ChannelNotificationMode.all,
      );
      expect(model.isMuted('channel:public'), isFalse);
      expect(model.mentionsOnlyThreads, isEmpty);
      expect(_chip(tester, Strings.notificationModeAll).selected, isTrue);

      await tester.tap(find.text(Strings.closeAction));
      await tester.pumpAndSettle();
    });

    testWidgets('the existing channel mute menu still toggles All and Muted', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(
        _app(ThreadRoute(model: model, threadKey: 'channel:public')),
      );
      await tester.pumpAndSettle();

      await _setMutedMenu(tester, Strings.muteConversation);
      expect(
        model.notificationModeFor('channel:public'),
        ChannelNotificationMode.muted,
      );
      expect(model.isMuted('channel:public'), isTrue);

      expect(find.text(Strings.muteConversation), findsNothing);
      await _setMutedMenu(tester, Strings.unmuteConversation);
      expect(
        model.notificationModeFor('channel:public'),
        ChannelNotificationMode.all,
      );
      expect(model.isMuted('channel:public'), isFalse);
    });

    testWidgets(
      'unmuting a stale both-keys channel means All, not Mentions only',
      (tester) async {
        _bigScreen(tester);
        final model = testModel();
        const key = 'channel:public';
        model.replaceMuted(<String>{key});
        model.replaceMentionsOnly(<String>{key});
        await tester.pumpWidget(
          _app(ThreadRoute(model: model, threadKey: key)),
        );
        await tester.pumpAndSettle();
        await _setMutedMenu(tester, Strings.unmuteConversation);
        expect(model.notificationModeFor(key), ChannelNotificationMode.all);
        expect(model.isMuted(key), isFalse);
        expect(model.mentionsOnlyThreads, isEmpty);
        await _openChannelInfo(tester);
        expect(_chip(tester, Strings.notificationModeAll).selected, isTrue);
        expect(
          _chip(tester, Strings.notificationModeMentions).selected,
          isFalse,
        );
      },
    );

    testWidgets('a muted channel shows Muted selected in channel info', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(
        _app(ThreadRoute(model: model, threadKey: 'channel:public')),
      );
      await tester.pumpAndSettle();
      await _setMutedMenu(tester, Strings.muteConversation);
      await _openChannelInfo(tester);
      expect(_chip(tester, Strings.notificationModeMuted).selected, isTrue);
      expect(_chip(tester, Strings.notificationModeAll).selected, isFalse);
    });
  });
}
