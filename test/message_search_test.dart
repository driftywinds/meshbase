import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/mesh_widgets.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/message_search_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

/// A store whose search can be made to hang or fail on demand.
class _ScriptedSearchStore extends AppStore {
  _ScriptedSearchStore(super.db);

  Completer<List<({String threadKey, ChatMessageView message})>>? gate;
  Object? failure;
  int searches = 0;
  String? lastQuery;

  @override
  Future<List<({String threadKey, ChatMessageView message})>> searchMessages(
    String query, {
    String? beforeId,
    int limit = AppStore.searchPageSize,
  }) async {
    searches++;
    lastQuery = query;
    if (failure != null) throw failure!;
    final pending = gate;
    if (pending != null) return pending.future;
    return super.searchMessages(query, beforeId: beforeId, limit: limit);
  }
}

Future<_ScriptedSearchStore> _memoryStore() async {
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  final store = _ScriptedSearchStore(db);
  addTearDown(store.close);
  return store;
}

Widget _app({required AppStore store, required dynamic model}) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: MessageSearchPage(
    model: model,
    controller: RadioController(model, store: store),
  ),
);

void main() {
  sqfliteFfiInit();
  for (final (width, scale) in [(360.0, 1.0), (360.0, 2.0), (800.0, 1.0)]) {
    testWidgets(
      'search title and four tools fit at $width dp and $scale scale',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 740);
        addTearDown(tester.view.reset);
        final model = testModel();
        final store = await _memoryStore();
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (c) => MediaQuery(
                      data: MediaQuery.of(c)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: MessageSearchPage(
                        model: model,
                        controller: RadioController(model, store: store),
                      ),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final title = find.descendant(
          of: find.byType(AppBar),
          matching: find.text(strings.searchMessagesTitle),
        );
        expect(
          tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
          isFalse,
        );
        expect(find.byType(BackButton), findsOneWidget);
        for (final label in [
          strings.savedMessages,
          strings.searchDay,
          strings.searchChannelSender,
          strings.starredMessages,
        ]) {
          final action = find.byTooltip(label);
          expect(action.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(action).overlaps(tester.getRect(title)),
            isFalse,
          );
          if (width == 360)
            expect(
              tester.getTopLeft(action).dy,
              greaterThanOrEqualTo(tester.getBottomLeft(title).dy),
            );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('sender filter fits keyboard and scrolls its helper text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(store: await _memoryStore(), model: testModel()),
    );
    await tester.tap(find.byTooltip(strings.searchChannelSender));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text(strings.applySender)).dy,
      lessThan(320),
    );
    await tester.ensureVisible(find.text(strings.channelWarning));
    await tester.pumpAndSettle();
    expect(find.text(strings.channelWarning).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'light search keeps late matches visible and clears from the field',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = await _memoryStore();
      await store.insertMessage(
        'channel:ops',
        ChatMessageView(
          id: 'late',
          text: '${'🌻' * 30} beacon',
          isOutbound: false,
          time: DateTime(2026),
        ),
      );
      final model = testModel();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: MessageSearchPage(
            model: model,
            controller: RadioController(model, store: store),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'beacon');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('…${'🌻' * 13} beacon'), findsOneWidget);
      expect(find.byIcon(Icons.tag), findsOneWidget);
      await tester.tap(find.byTooltip(strings.clearSearch));
      await tester.pumpAndSettle();
      expect(find.byType(EmptyState), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'typing coalesces, submit flushes once and clear invalidates a late read',
    (tester) async {
      final store = await _memoryStore();
      final gate =
          Completer<List<({String threadKey, ChatMessageView message})>>();
      store.gate = gate;
      await tester.pumpWidget(_app(store: store, model: testModel()));
      for (final term in ['a', 'ab', 'abc']) {
        await tester.enterText(find.byType(TextField), term);
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(store.searches, 0);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 300));
      expect(store.searches, 1);
      expect(store.lastQuery, 'abc');
      await tester.enterText(find.byType(TextField), '');
      gate.complete([]);
      await tester.pump();
      expect(find.text(strings.noMessagesMatch), findsNothing);
      expect(find.byType(LoadingView), findsNothing);
      await tester.enterText(find.byType(TextField), 'later');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
      expect(store.searches, 1);
    },
  );

  testWidgets('205 same-second matches page newest first without gaps', (
    tester,
  ) async {
    final store = await _memoryStore();
    for (var i = 0; i < 205; i++) {
      await store.insertMessage(
        'contact:mc-c',
        ChatMessageView(
          id: 'id-$i',
          text: 'literal %_ $i',
          isOutbound: false,
          time: DateTime(2026),
        ),
      );
    }
    final ids = await store.searchMessageIds('%_');
    expect(ids, List.generate(200, (i) => 'id-${204 - i}'));
    final tail = await store.searchMessages('%_', beforeId: ids.last);
    expect(
      tail.map((entry) => entry.message.id),
      List.generate(5, (i) => 'id-${4 - i}'),
    );
    await tester.pumpWidget(_app(store: store, model: testModel()));
    await tester.enterText(find.byType(TextField), '%_');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('literal %_ 204'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(strings.loadOlderMessages),
      1300,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text(strings.loadOlderMessages));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -750));
    await tester.pumpAndSettle();
    expect(find.text('literal %_ 0'), findsOneWidget);
    expect(find.text(strings.loadOlderMessages), findsNothing);
  });

  testWidgets(
    'an older hit opens at the exact message, back preserves search and a deleted hit is explained',
    (tester) async {
      final store = await _memoryStore();
      for (var i = 0; i < 202; i++) {
        await store.insertMessage(
          'contact:mc-c',
          ChatMessageView(
            id: 'item-$i',
            text: i == 0 || i == 201 ? 'match $i' : 'context $i',
            isOutbound: false,
            time: DateTime(2026),
          ),
        );
      }
      await tester.pumpWidget(_app(store: store, model: testModel()));
      await tester.enterText(find.byType(TextField), 'match');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('match 0'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('search-hit-item-0')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text('context 1'), findsOneWidget);
      expect(find.text('match 201'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('match'), findsOneWidget);
      await store.clearThread('contact:mc-c');
      await tester.tap(find.text('match 201'));
      await tester.pumpAndSettle();
      expect(find.text('This message is no longer available.'), findsOneWidget);
    },
  );

  testWidgets('search finds stored history and opens its conversation', (
    tester,
  ) async {
    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppStore.schemaVersion,
        onCreate: (Database db, int version) => AppStore.createSchema(db),
      ),
    );
    final store = AppStore(db);
    addTearDown(store.close);
    await store.insertMessage(
      'contact:mc-c',
      ChatMessageView(
        id: 'search-1',
        text: 'the repeater is loud tonight',
        isOutbound: false,
        time: DateTime(2026, 1, 2, 12),
      ),
    );
    final model = testModel();
    final controller = RadioController(model, store: store);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: MessageSearchPage(model: model, controller: controller),
      ),
    );
    await tester.enterText(find.byType(TextField), 'repeater is loud');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('the repeater is loud tonight'), findsOneWidget);
    expect(find.text('MC C'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nothing at all');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text(strings.noMessagesMatch), findsOneWidget);
  });

  testWidgets('a search in flight shows the loading state', (tester) async {
    final store = await _memoryStore();
    final gate =
        Completer<List<({String threadKey, ChatMessageView message})>>();
    store.gate = gate;
    final model = testModel();
    await tester.pumpWidget(_app(store: store, model: model));

    await tester.enterText(find.byType(TextField), 'repeater');
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.byType(EmptyState), findsNothing);

    gate.complete(<({String threadKey, ChatMessageView message})>[
      (
        threadKey: 'contact:mc-c',
        message: ChatMessageView(
          id: 'search-2',
          text: 'the repeater is loud tonight',
          isOutbound: false,
          time: DateTime(2026, 1, 2, 12),
        ),
      ),
    ]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(LoadingView), findsNothing);
    expect(find.text('the repeater is loud tonight'), findsOneWidget);
  });

  testWidgets(
    'a store error during search shows LoadFailure and retry runs the query again',
    (tester) async {
      final store = await _memoryStore();
      store.failure = StateError('database is locked');
      final model = testModel();
      await tester.pumpWidget(_app(store: store, model: model));

      await tester.enterText(find.byType(TextField), 'repeater');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump(const Duration(milliseconds: 220));

      // The failure is shown inside the page, not left as an unhandled async
      // error that hides the reason and keeps showing the hint.
      expect(find.byType(LoadFailure), findsOneWidget);
      expect(find.text(strings.loadFailed), findsOneWidget);
      expect(find.byType(EmptyState), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(store.searches, 1);

      // Retry after the store recovers runs the same query and shows results.
      store.failure = null;
      await tester.tap(find.text(strings.refreshAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(store.searches, 2);
      expect(store.lastQuery, 'repeater');
      expect(find.byType(LoadFailure), findsNothing);
    },
  );

  testWidgets('clearing the query resets an error to the hint', (tester) async {
    final store = await _memoryStore();
    store.failure = StateError('database is closed');
    final model = testModel();
    await tester.pumpWidget(_app(store: store, model: model));

    await tester.enterText(find.byType(TextField), 'repeater');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(LoadFailure), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.byType(LoadFailure), findsNothing);
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.text(strings.searchMessagesHint), findsWidgets);
  });
}
