import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/contact_directory.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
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

class _Store extends Fake implements AppStore {
  @override
  final _Memory directory = _Memory();
}

void main() {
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
