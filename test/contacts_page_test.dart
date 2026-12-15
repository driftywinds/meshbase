import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';

import 'fixtures.dart';

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: ContactsPage(model: model),
);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('contacts', () {
    testWidgets('lists contacts with the real count and their path', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      expect(find.text('4 contacts'), findsOneWidget);
      expect(find.text('MC C'), findsOneWidget);
      expect(find.text('North repeater'), findsOneWidget);
      expect(find.text('Path: Direct'), findsWidgets);
      expect(find.text('Path: Direct · 2 hops'), findsOneWidget);
      expect(find.text('Path: Direct · 3 hops'), findsOneWidget);
      // A contact with a position shows the pin.
      expect(find.byIcon(Icons.place_outlined), findsOneWidget);
    });

    testWidgets('an empty address book explains itself', (tester) async {
      await tester.pumpWidget(_app(AppModel()));

      expect(find.text(Strings.contactsEmptyTitle), findsOneWidget);
      expect(find.text(Strings.contactsEmptyBody), findsOneWidget);
    });

    testWidgets('infrastructure rows carry a type chip, glyph and age', (
      tester,
    ) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      expect(find.text('Repeater'), findsOneWidget);
      expect(find.text('Room server'), findsOneWidget);
      expect(find.byIcon(Icons.cell_tower), findsOneWidget);
      expect(find.text('12m ago'), findsOneWidget);
    });

    testWidgets('search filters by name and by key prefix', (tester) async {
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.enterText(find.byType(TextField), 'repeater');
      await tester.pump();
      expect(find.text('North repeater'), findsOneWidget);
      expect(find.text('Anne'), findsNothing);

      await tester.enterText(find.byType(TextField), 'b3700e');
      await tester.pump();
      expect(find.text('Anne'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();
      expect(find.text(Strings.noContactsMatch), findsOneWidget);
    });

    testWidgets('a contact detail shows its fields and actions', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();

      expect(find.text(Strings.publicKeyLabel), findsOneWidget);
      expect(
        find.text(
          'a2700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8',
        ),
        findsOneWidget,
      );
      expect(find.text(Strings.messageAction), findsOneWidget);
      expect(find.text(Strings.resetPathAction), findsOneWidget);
      expect(find.text(Strings.removeContactAction), findsOneWidget);
    });

    testWidgets('resetting a path marks it flood', (tester) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.resetPathAction));
      await tester.pump();

      expect(model.contactById('mc-c')?.pathDirect, isFalse);
      expect(find.text(Strings.pathUnknown), findsOneWidget);
    });

    testWidgets('removing a contact asks first and then removes it', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.removeContactAction));
      await tester.pumpAndSettle();

      expect(find.text(Strings.removeContactConfirmTitle), findsOneWidget);
      await tester.tap(find.text(Strings.removeAction));
      await tester.pumpAndSettle();

      expect(model.contactById('mc-c'), isNull);
      expect(find.text('MC C'), findsNothing);
      expect(find.text('3 contacts'), findsOneWidget);
    });

    testWidgets('cancelling the removal keeps the contact', (tester) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.removeContactAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();

      expect(model.contactById('mc-c'), isNotNull);
      expect(find.text(Strings.publicKeyLabel), findsOneWidget);
    });

    testWidgets('the message button opens the direct thread', (tester) async {
      _bigScreen(tester);
      final model = testModel();
      await tester.pumpWidget(_app(model));

      await tester.tap(find.text('MC C'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.messageAction));
      await tester.pumpAndSettle();

      expect(find.text('hey, are you on the mesh?'), findsOneWidget);
    });
  });
}
