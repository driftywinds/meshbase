import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_library.dart';
import 'package:meshbase/core/contact_directory.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshbase/features/contacts/directory_page.dart';

import 'fixtures.dart';

class _Memory extends Fake implements ContactDirectory {
  final data = <String, DirectoryEntry>{};
  @override
  Future<Map<String, DirectoryEntry>> load(String radio) async => data;
  @override
  Future<void> save(String radio, DirectoryEntry item) async {
    data[item.snapshot.publicKeyHex] = item;
  }
}

class _Library extends ChangeNotifier implements ChatLibrary {
  @override
  int? tone(String key) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Store extends Fake implements AppStore {
  @override
  final library = _Library();
  @override
  final _Memory directory = _Memory();
  @override
  Future<String?> loadContactsSort() async => null;
}

void main() {
  testWidgets('Archive shares the action row and notes save above keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 792);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _Store();
    final radio = RadioController(testModel(), store: store);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactsPage(model: radio.model, controller: radio),
      ),
    );
    await tester.pumpAndSettle();
    final buttons = ['archive', 'heard', 'share-me']
        .map(
          (name) =>
              tester.getRect(find.byKey(ValueKey<String>('contacts-$name'))),
        )
        .toList();
    expect(buttons.map((r) => r.center.dy).toSet(), hasLength(1));
    expect(
      buttons[1].left - buttons[0].right,
      closeTo(buttons[2].left - buttons[1].right, 1),
    );
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MC C'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(
      tester.getRect(fields.last).top - tester.getRect(fields.first).bottom,
      greaterThanOrEqualTo(16),
    );
    await tester.enterText(fields.last, 'Testing');
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Save locally')).dy, lessThan(452));
    await tester.tap(find.text('Save locally'));
    await tester.pumpAndSettle();
    expect(store.directory.data.values.single.note, 'Testing');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'save a local group, filter by it and cancel archive on narrow phones',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _Store();
      final radio = RadioController(testModel(), store: store);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: DirectoryPage(radio: radio),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Family');
      await tester.tap(find.text('Save locally'));
      await tester.pumpAndSettle();
      expect(store.directory.data.values.single.groups, {'Family'});
      await tester.enterText(find.byType(TextField), 'family');
      await tester.pumpAndSettle();
      expect(find.text('Anne'), findsNothing);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Archive selected'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Conversation history'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(radio.model.contacts, hasLength(4));
      expect(tester.takeException(), isNull);
    },
  );
}
