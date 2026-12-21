import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/message_filters.dart';
import 'package:meshbase/features/settings/message_filters_page.dart';

import 'fixtures.dart';

class _Store extends Fake implements AppStore {
  MessageFilters rules = MessageFilters();
  bool fail = false;
  Completer<void>? loading;
  final List<HiddenMessage> items = [];
  @override
  Future<MessageFilters> loadFilters() async {
    await loading?.future;
    if (fail) throw StateError('unavailable');
    return rules;
  }

  @override
  Future<void> saveFilters(MessageFilters value) async {
    rules = value;
  }

  @override
  Future<List<HiddenMessage>> hiddenMessages() async => [...items];
  @override
  Future<bool> resolveHidden(
    HiddenMessage item, {
    required bool restore,
  }) async => items.remove(item);
}

void main() {
  testWidgets('loading, retry, empty review and return to filters', (
    tester,
  ) async {
    final store = _Store()
      ..loading = Completer<void>()
      ..fail = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: MessageFiltersPage(store: store, model: testModel()),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    store.loading!.complete();
    await tester.pumpAndSettle();
    store.fail = false;
    await tester.tap(find.textContaining('Retry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hidden messages'));
    await tester.pumpAndSettle();
    expect(find.text('No hidden messages'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Block contact'), findsOneWidget);
  });
  testWidgets(
    'block a contact, block a name and restore hidden text without unblocking',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = testModel();
      final store = _Store();
      store.items.add((
        thread: 'channel:public',
        reason: 'Blocked channel name',
        message: ChatMessageView(
          id: 'hidden',
          text: 'test restore',
          isOutbound: false,
          time: DateTime(2026),
        ),
      ));
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: MessageFiltersPage(store: store, model: model),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Block contact');
      await tap('Anne');
      expect(store.rules.contacts.keys, contains('contact:anne'));
      await tap('Block channel name');
      await tester.enterText(find.byType(TextField), 'ALICE');
      await tap('Save');
      expect(store.rules.names, {'alice'});
      await tap('Hidden messages');
      expect(find.text('Blocked channel name'), findsOneWidget);
      expect(find.text('test restore'), findsOneWidget);
      final unread = model.unreadFor('channel:public');
      await tap('Restore');
      expect(model.unreadFor('channel:public'), unread + 1);
      expect(store.rules.names, {'alice'});
      expect(find.text('No hidden messages'), findsOneWidget);
    },
  );
}
