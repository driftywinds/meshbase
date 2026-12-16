import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/message_search_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';

void main() {
  sqfliteFfiInit();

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
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('the repeater is loud tonight'), findsOneWidget);
    expect(find.text('MC C'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nothing at all');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(Strings.noMessagesMatch), findsOneWidget);
  });
}
