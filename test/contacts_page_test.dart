import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contacts_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fixtures.dart';
import 'menu_helpers.dart';

Widget _app(AppModel model) => MaterialApp(
  theme: MeshbaseTheme.dark(),
  home: ContactsPage(model: model),
);

Widget _appWithController(AppModel model, RadioController controller) =>
    MaterialApp(
      theme: MeshbaseTheme.dark(),
      home: ContactsPage(model: model, controller: controller),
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

    testWidgets('a long contact name is not clipped on a phone-width row', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final model = testModel();
      model.putContact(
        model
            .contactById('north-repeater')!
            .copyWith(name: "drifty's MC Repeater"),
      );
      await tester.pumpWidget(_app(model));

      final title = find.text("drifty's MC Repeater");
      expect(title, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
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

    testWidgets('the contact menu adds a favourite and marks it in the radio', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final model = controller.model;
      await tester.pumpWidget(_appWithController(model, controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'drifty'),
          matching: find.byTooltip(Strings.moreTooltip),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(Strings.addFavouriteAction), findsOneWidget);
      await tester.tap(find.text(Strings.addFavouriteAction));
      await tester.pumpAndSettle();

      expect(find.text(Strings.favouriteAdded), findsOneWidget);
      final frames = transport.sent
          .where((f) => f[0] == Command.addUpdateContact)
          .toList();
      expect(frames, hasLength(1));
      expect(frames.single[34] & 0x01, 1);
    });

    testWidgets('editing a local name sends nothing to the radio', (
      tester,
    ) async {
      _bigScreen(tester);
      final (controller, transport) = await menuRadio();
      final model = controller.model;
      await tester.pumpWidget(_appWithController(model, controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('drifty'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(Strings.localNameEditAction));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Goreth');
      await tester.tap(find.text(Strings.saveAction));
      await tester.pumpAndSettle();

      expect(controller.model.contactById('010203040506')!.name, 'drifty');
      expect(controller.model.contactById('010203040506')!.localName, 'Goreth');
      expect(
        transport.sent.where((f) => f[0] == Command.addUpdateContact),
        isEmpty,
      );
      expect(find.text('Goreth'), findsWidgets);
    });

    testWidgets(
      'editing a node name writes the radio and keeps the local name',
      (tester) async {
        _bigScreen(tester);
        final (controller, transport) = await menuRadio();
        final model = controller.model;
        model.putContact(
          model.contactById('010203040506')!.copyWith(localName: 'Headless'),
        );
        final base = transport.onSend!;
        List<int>? updated;
        transport.onSend = (Uint8List frame) {
          if (frame[0] == Command.addUpdateContact) {
            updated = frame.toList()..[0] = 0x03;
            if (updated!.length == 144) {
              updated = <int>[...updated!, 100, 0, 0, 0];
            }
            transport.emit(<int>[0x00]);
          } else if (frame[0] == Command.getContacts && updated != null) {
            transport.emit(<int>[0x02, 1, 0, 0, 0]);
            transport.emit(updated!);
            transport.emit(<int>[0x04, 5, 0, 0, 0]);
          } else {
            base(frame);
          }
        };
        await tester.pumpWidget(_appWithController(model, controller));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Headless'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(Strings.nodeNameEditAction));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Falroth');
        await tester.tap(find.text(Strings.saveAction));
        await tester.pumpAndSettle();

        expect(updated, isNotNull);
        final contact = model.contactById('010203040506')!;
        expect(contact.name, 'Falroth');
        expect(contact.advertName, 'drifty');
        expect(contact.localName, 'Headless');
        expect(find.text(Strings.nodeNameSaved), findsOneWidget);
      },
    );

    testWidgets('a local name changes the list but not the node name in info', (
      tester,
    ) async {
      _bigScreen(tester);
      final model = testModel();
      model.putContact(
        model.contactById('mc-c')!.copyWith(localName: 'Field team'),
      );
      await tester.pumpWidget(_app(model));

      expect(find.text('Field team'), findsOneWidget);
      expect(find.text('MC C'), findsNothing);
      await tester.tap(find.text('Field team'));
      await tester.pumpAndSettle();

      expect(find.text('MC C'), findsWidgets);
      expect(find.text('Field team'), findsOneWidget);
      expect(find.text(Strings.nodeNameLabel), findsOneWidget);
      expect(find.text(Strings.localNameLabel), findsOneWidget);
    });

    testWidgets('a favourite contact menu offers to remove it', (tester) async {
      final (controller, _) = await menuRadio();
      final model = controller.model;
      final contact = model.contactById('010203040506')!;
      model.putContact(contact.copyWith(flags: contact.flags | 0x01));
      await tester.pumpWidget(_appWithController(model, controller));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'drifty'),
          matching: find.byTooltip(Strings.moreTooltip),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(Strings.removeFavouriteAction), findsOneWidget);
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
