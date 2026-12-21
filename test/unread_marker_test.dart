import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

DateTime _todayAt(int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour, minute);
}

ChatMessageView _msg(
  String id,
  String text, {
  required bool out,
  required DateTime time,
  MessageStatus? status,
}) {
  return ChatMessageView(
    id: id,
    text: text,
    isOutbound: out,
    status: out ? (status ?? MessageStatus.sent) : null,
    time: time,
  );
}

Future<AppStore> _memoryStore() async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  return AppStore(db);
}

void main() {
  sqfliteFfiInit();

  testWidgets('the unread divider sits above the first unread inbound bubble', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final time = _todayAt(10, 0);
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'drifty',
          isChannel: false,
          unreadAtOpen: 2,
          unreadFirstMessageId: 'first-unread',
          messages: <ChatMessageView>[
            _msg('old-in', 'older inbound', out: false, time: time),
            _msg(
              'old-out',
              'older outbound',
              out: true,
              time: time.add(const Duration(minutes: 1)),
            ),
            _msg(
              'first-unread',
              'first unread',
              out: false,
              time: time.add(const Duration(minutes: 2)),
            ),
            _msg(
              'mid-out',
              'outbound between',
              out: true,
              time: time.add(const Duration(minutes: 3)),
            ),
            _msg(
              'second-unread',
              'second unread',
              out: false,
              time: time.add(const Duration(minutes: 4)),
            ),
          ],
        ),
      ),
    );

    expect(find.text(strings.unreadMessages(2)), findsOneWidget);
    expect(find.bySemanticsLabel(strings.unreadMessages(2)), findsOneWidget);
    final marker = tester.getRect(find.text(strings.unreadMessages(2)));
    expect(
      marker.bottom,
      lessThan(tester.getTopLeft(find.text('first unread')).dy),
    );
    expect(
      marker.top,
      greaterThan(tester.getBottomLeft(find.text('older outbound')).dy),
    );
    semantics.dispose();
  });

  testWidgets('a thread opened with zero unread messages has no divider', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'drifty',
          isChannel: false,
          messages: <ChatMessageView>[
            _msg('in', 'hello', out: false, time: _todayAt(10, 0)),
          ],
        ),
      ),
    );
    expect(find.textContaining('unread message'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('unread message')), findsNothing);
  });

  testWidgets(
    'the marker waits at the loaded-page edge and moves to the real first '
    'unread message once older pages arrive',
    (tester) async {
      final time = _todayAt(10, 0);
      final loaded = <ChatMessageView>[
        _msg('out-old', 'page outbound', out: true, time: time),
        _msg(
          'in-a',
          'page unread a',
          out: false,
          time: time.add(const Duration(minutes: 1)),
        ),
        _msg(
          'anchor',
          'page unread anchor',
          out: false,
          time: time.add(const Duration(minutes: 2)),
        ),
      ];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            unreadAtOpen: 4,
            unreadFirstMessageId: 'old-unread-1',
            messages: loaded,
          ),
        ),
      );
      expect(find.text(strings.unreadAbovePage), findsOneWidget);
      expect(find.text(strings.unreadMessages(4)), findsNothing);
      expect(
        tester.getTopLeft(find.text(strings.unreadAbovePage)).dy,
        lessThan(tester.getTopLeft(find.text('page outbound')).dy),
      );

      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            unreadAtOpen: 4,
            unreadFirstMessageId: 'old-unread-1',
            messages: <ChatMessageView>[
              _msg(
                'old-unread-1',
                'oldest unread',
                out: false,
                time: time.subtract(const Duration(minutes: 10)),
              ),
              _msg(
                'old-unread-2',
                'second oldest unread',
                out: false,
                time: time.subtract(const Duration(minutes: 9)),
              ),
              ...loaded,
            ],
          ),
        ),
      );
      await tester.pump();

      expect(find.text(strings.unreadAbovePage), findsNothing);
      expect(find.text(strings.unreadMessages(4)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(strings.unreadMessages(4))).dy,
        lessThan(tester.getTopLeft(find.text('oldest unread')).dy),
      );
    },
  );

  testWidgets(
    'ThreadRoute captures the count before marking read and new messages '
    'while open never move the divider',
    (tester) async {
      final model = testModel();
      expect(model.unreadFor('channel:ops'), 2);
      await tester.pumpWidget(
        _app(ThreadRoute(model: model, threadKey: 'channel:ops')),
      );
      await tester.pumpAndSettle();
      expect(model.unreadFor('channel:ops'), 0);
      expect(find.text(strings.unreadMessages(2)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(strings.unreadMessages(2))).dy,
        lessThan(tester.getTopLeft(find.text('Net check at 20:00')).dy),
      );

      model.addMessage(
        'channel:ops',
        ChatMessageView(
          id: 'live-1',
          text: 'live while open',
          isOutbound: false,
          senderName: 'anne',
          time: DateTime.now(),
        ),
        unread: true,
      );
      await tester.pump();

      expect(model.unreadFor('channel:ops'), 0);
      expect(find.text('live while open'), findsOneWidget);
      expect(find.text(strings.unreadMessages(2)), findsOneWidget);
      expect(find.text(strings.unreadAbovePage), findsNothing);
      final marker = tester.getRect(find.text(strings.unreadMessages(2)));
      final firstUnread = tester.getRect(find.text('Net check at 20:00'));
      final live = tester.getRect(find.text('live while open'));
      expect(marker.bottom, lessThan(firstUnread.top));
      expect(firstUnread.bottom, lessThan(live.top));
    },
  );

  testWidgets(
    'a restored unread count opens with the divider and a restart after '
    'reading has no unread left',
    (tester) async {
      final store = await _memoryStore();
      await store.saveDevice(testModel().device!);
      final time = _todayAt(10, 0);
      await store.insertMessage(
        'contact:a1',
        _msg('seen', 'already read', out: false, time: time),
      );
      await store.markThreadRead('contact:a1');
      await store.insertMessage(
        'contact:a1',
        _msg(
          'u1',
          'first unread',
          out: false,
          time: time.add(const Duration(minutes: 1)),
        ),
      );
      await store.insertMessage(
        'contact:a1',
        _msg(
          'out-1',
          'my reply',
          out: true,
          time: time.add(const Duration(minutes: 2)),
        ),
      );
      await store.insertMessage(
        'contact:a1',
        _msg(
          'u2',
          'second unread',
          out: false,
          time: time.add(const Duration(minutes: 3)),
        ),
      );
      expect(await store.loadUnreadCounts(), <String, int>{'contact:a1': 2});

      final model = AppModel();
      final controller = RadioController(model, store: store);
      await tester.runAsync(() => controller.restore());
      expect(model.unreadFor('contact:a1'), 2);
      expect(model.unreadFirstMessageIdFor('contact:a1'), 'u1');

      final originalRead = model.onThreadRead!;
      final persisted = Completer<void>();
      model.onThreadRead = (String key) async {
        await originalRead(key);
        if (!persisted.isCompleted) persisted.complete();
      };
      await tester.pumpWidget(
        _app(
          ThreadRoute(
            model: model,
            threadKey: 'contact:a1',
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(strings.unreadMessages(2)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(strings.unreadMessages(2))).dy,
        lessThan(tester.getTopLeft(find.text('first unread')).dy),
      );
      expect(model.unreadFor('contact:a1'), 0);
      await tester.runAsync(() => persisted.future);
      expect(await store.loadUnreadCounts(), isEmpty);

      // A fresh model and controller over the same store is a restart.
      await tester.pumpWidget(const SizedBox.shrink());
      final restartedModel = AppModel();
      final restarted = RadioController(restartedModel, store: store);
      await tester.runAsync(() => restarted.restore());
      expect(restartedModel.unreadFor('contact:a1'), 0);
      expect(restartedModel.messagesFor('contact:a1'), hasLength(4));
      await tester.pumpWidget(
        _app(
          ThreadRoute(
            model: restartedModel,
            threadKey: 'contact:a1',
            controller: restarted,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(strings.unreadMessages(2)), findsNothing);
      expect(find.text(strings.unreadAbovePage), findsNothing);
      expect(restartedModel.unreadFirstMessageIdFor('contact:a1'), isNull);
      await store.close();
    },
  );

  testWidgets(
    'a slow peer clock keeps the persisted unread boundary on the new message',
    (tester) async {
      final store = await _memoryStore();
      await store.saveDevice(testModel().device!);
      final time = _todayAt(10, 0);
      await store.insertMessage(
        'contact:a1',
        _msg('r', 'read at ten', out: false, time: time),
      );
      await store.markThreadRead('contact:a1');
      await store.insertMessage(
        'contact:a1',
        _msg(
          'u',
          'new but slow clock',
          out: false,
          time: time.subtract(const Duration(minutes: 1)),
        ),
      );

      final unread = await store.loadUnreadState();
      expect(unread.counts, <String, int>{'contact:a1': 1});
      expect(unread.boundaries, <String, String>{'contact:a1': 'u'});

      final model = AppModel();
      final controller = RadioController(model, store: store);
      await tester.runAsync(() => controller.restore());
      expect(model.unreadFor('contact:a1'), 1);
      expect(model.unreadFirstMessageIdFor('contact:a1'), 'u');
      expect(
        model.messagesFor('contact:a1').map((ChatMessageView m) => m.id),
        <String>['u', 'r'],
      );

      final originalRead = model.onThreadRead!;
      final persisted = Completer<void>();
      model.onThreadRead = (String key) async {
        await originalRead(key);
        if (!persisted.isCompleted) persisted.complete();
      };
      await tester.pumpWidget(
        _app(
          ThreadRoute(
            model: model,
            threadKey: 'contact:a1',
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(strings.unreadMessages(1)), findsOneWidget);
      expect(find.text(strings.unreadAbovePage), findsNothing);
      final marker = tester.getRect(find.text(strings.unreadMessages(1)));
      final newUnread = tester.getRect(find.text('new but slow clock'));
      final read = tester.getRect(find.text('read at ten'));
      expect(marker.bottom, lessThan(newUnread.top));
      expect(newUnread.bottom, lessThan(read.top));
      expect(model.unreadFirstMessageIdFor('contact:a1'), isNull);
      await tester.runAsync(() => persisted.future);
      expect(await store.loadUnreadCounts(), isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      final restartedModel = AppModel();
      final restarted = RadioController(restartedModel, store: store);
      await tester.runAsync(() => restarted.restore());
      expect(restartedModel.unreadFor('contact:a1'), 0);
      expect(restartedModel.unreadFirstMessageIdFor('contact:a1'), isNull);
      await store.close();
    },
  );

  testWidgets(
    'jump to latest returns to the newest message without removing the '
    'unread divider',
    (tester) async {
      final base = _todayAt(12, 0);
      final messages = <ChatMessageView>[
        for (var i = 0; i < 70; i++)
          i == 69
              ? _msg(
                  'newest-unread',
                  'newest unread',
                  out: false,
                  time: base.add(Duration(seconds: i * 10)),
                )
              : _msg(
                  'history-$i',
                  'history $i',
                  out: true,
                  time: base.add(Duration(seconds: i * 10)),
                ),
      ];
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            unreadAtOpen: 1,
            unreadFirstMessageId: 'newest-unread',
            messages: messages,
          ),
        ),
      );
      await tester.pump();

      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, 0);
      expect(find.text(strings.unreadMessages(1)), findsOneWidget);

      scrollable.position.jumpTo(500);
      await tester.pump();
      await tester.tap(find.byTooltip(strings.jumpToLatestTooltip));
      await tester.pumpAndSettle();

      expect(scrollable.position.pixels, 0);
      expect(find.text(strings.unreadMessages(1)), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(strings.unreadMessages(1))).dy,
        lessThan(tester.getTopLeft(find.text('newest unread')).dy),
      );
    },
  );

  testWidgets('scrollback exposes End of history and a failed page can retry', (
    tester,
  ) async {
    var calls = 0;
    final messages = <ChatMessageView>[
      for (var i = 0; i < 40; i++)
        _msg('history-$i', 'history $i', out: false, time: _todayAt(9, i % 60)),
    ];
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'drifty',
          isChannel: false,
          messages: messages,
          onLoadOlder: () async {
            calls++;
            if (calls == 1) throw StateError('storage unavailable');
            return 0;
          },
        ),
      ),
    );
    await tester.pump();
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    // The reversed lazy list builds older rows as the reader approaches them.
    // Advance a viewport at a time; extent estimates alone can skip rows.
    for (
      var i = 0;
      i < 20 && find.text(strings.loadOlderMessages).evaluate().isEmpty;
      i++
    ) {
      scrollable.position.jumpTo(
        scrollable.position.pixels + scrollable.position.viewportDimension,
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.loadOlderMessages));
    await tester.pump();
    expect(find.text(strings.olderMessagesFailed), findsOneWidget);
    expect(find.text(strings.endOfHistory), findsNothing);
    await tester.tap(find.text(strings.retryOlderAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.endOfHistory), findsOneWidget);
    expect(find.text(strings.loadOlderMessages), findsNothing);
    expect(calls, 2);
  });

  testWidgets('Jump to unread scrolls back to the first unread boundary', (
    tester,
  ) async {
    final messages = <ChatMessageView>[
      _msg('old-1', 'old 1', out: false, time: _todayAt(10, 1)),
      _msg('old-2', 'old 2', out: false, time: _todayAt(10, 2)),
      _msg('old-3', 'old 3', out: false, time: _todayAt(10, 3)),
      _msg('old-4', 'old 4', out: false, time: _todayAt(10, 4)),
      _msg('old-5', 'old 5', out: false, time: _todayAt(10, 5)),
      for (var i = 0; i < 90; i++)
        _msg('new-$i', 'new $i', out: false, time: _todayAt(11, i)),
    ];
    await tester.pumpWidget(
      _app(
        ChatThreadPage(
          threadKey: 'contact:drifty',
          title: 'drifty',
          isChannel: false,
          messages: messages,
          unreadAtOpen: 1,
          unreadFirstMessageId: 'old-5',
        ),
      ),
    );
    await tester.pump();
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    for (
      var i = 0;
      i < 20 &&
          scrollable.position.pixels < scrollable.position.maxScrollExtent;
      i++
    ) {
      scrollable.position.jumpTo(
        scrollable.position.pixels + scrollable.position.viewportDimension,
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.pump();
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    final viewport = tester.getRect(find.byType(ListView));
    await tester.tap(find.byTooltip(strings.jumpToUnreadTooltip));
    await tester.pumpAndSettle();
    // The lazy list estimate may equal max until older rows are built. The
    // observable outcome is that the unread row and boundary pill are now on
    // screen (rather than the page-edge unread anchor).
    final afterTop = tester.getTopLeft(find.text('old 5')).dy;
    expect(afterTop, inInclusiveRange(viewport.top, viewport.bottom));
    expect(find.text(strings.unreadAbovePage), findsNothing);
    expect(find.text(strings.unreadMessages(1)), findsOneWidget);
  });

  test('the first unread inbound message is remembered as the in-memory '
      'boundary until read', () {
    final model = AppModel();
    model.addMessage(
      'contact:a1',
      _msg('first', 'first', out: false, time: _todayAt(10, 0)),
      unread: true,
    );
    model.addMessage(
      'contact:a1',
      _msg('second', 'second', out: false, time: _todayAt(10, 1)),
      unread: true,
    );
    expect(model.unreadFor('contact:a1'), 2);
    expect(model.unreadFirstMessageIdFor('contact:a1'), 'first');
    model.markRead('contact:a1');
    expect(model.unreadFor('contact:a1'), 0);
    expect(model.unreadFirstMessageIdFor('contact:a1'), isNull);
  });
}
