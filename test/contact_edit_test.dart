import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_edit_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'radio_controller_test.dart' show scriptedTransport;

Future<(RadioController, FakeTransport)> _connected({AppStore? store}) async {
  final controller = RadioController(AppModel(), store: store);
  final transport = scriptedTransport();
  final base = transport.onSend!;
  List<int>? updated;
  transport.onSend = (Uint8List frame) {
    if (frame[0] == Command.addUpdateContact) {
      // A contact response frame has the same layout as the update command,
      // with the response code (0x03) in place of the opcode (0x09).
      updated = frame.toList()..[0] = 0x03;
      // The radio stamps the current lastmod the command omitted, so its
      // stored contact response carries the 148-byte frame.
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
  await controller.attach(transport);
  return (controller, transport);
}

Uint8List _paddedPath(String hex) {
  final bytes = <int>[
    for (var i = 0; i + 1 < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  return Uint8List.fromList(<int>[
    ...bytes,
    ...List<int>.filled(64 - bytes.length, 0),
  ]);
}

void main() {
  sqfliteFfiInit();
  testWidgets(
    'a failed local name save retries only the alias after a radio edit',
    (tester) async {
      tester.view.physicalSize = const Size(900, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppStore.schemaVersion,
          onCreate: (db, version) => AppStore.createSchema(db),
        ),
      );
      final store = AppStore(db);
      final (controller, transport) = await _connected(store: store);
      final contact = controller.model.contactById('010203040506')!;
      await db.execute("""
      CREATE TRIGGER block_alias BEFORE INSERT ON contacts
      WHEN NEW.localName = 'Alias' BEGIN SELECT RAISE(ABORT, 'full'); END
    """);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ContactEditPage(controller: controller, contact: contact),
        ),
      );
      final fields = find.byType(TextField);
      expect(
        tester.getTopLeft(fields.at(1)).dy -
            tester.getBottomLeft(fields.first).dy,
        greaterThanOrEqualTo(16),
      );
      await tester.enterText(find.byType(TextField).first, 'New name');
      await tester.enterText(find.byType(TextField).at(1), 'Alias');
      final save = find.widgetWithText(FilledButton, Strings.saveAction);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(controller.model.contactById(contact.id)!.name, 'New name');
      expect(
        controller.model.contactById(contact.id)!.localName,
        contact.localName,
      );
      expect(find.textContaining('Radio changes saved'), findsOneWidget);
      expect(find.text('Alias'), findsOneWidget);
      await db.execute('DROP TRIGGER block_alias');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        transport.sent.where((frame) => frame[0] == Command.addUpdateContact),
        hasLength(1),
      );
      expect(controller.model.contactById(contact.id)!.localName, 'Alias');
      final saved = (await store.loadContacts()).singleWhere(
        (c) => c.id == contact.id,
      );
      expect(saved.localName, 'Alias');
      expect(saved.name, 'New name');
      await store.close();
    },
  );

  testWidgets('saving locks all fields until the pending radio reply arrives', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final (controller, transport) = await _connected();
    final contact = controller.model.contactById('010203040506')!;
    final base = transport.onSend!;
    late Uint8List pending;
    transport.onSend = (frame) {
      if (frame[0] == Command.addUpdateContact) {
        pending = frame;
      } else {
        base(frame);
      }
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactEditPage(controller: controller, contact: contact),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'New name');
    await tester.enterText(find.byType(TextField).at(1), 'Alias');
    await tester.tap(find.widgetWithText(FilledButton, Strings.saveAction));
    await tester.pump();
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .every((field) => field.enabled == false),
      isTrue,
    );
    expect(
      tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .every((tile) => tile.onChanged == null),
      isTrue,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<ContactType>>(
            find.byType(DropdownButtonFormField<ContactType>),
          )
          .onChanged,
      isNull,
    );
    base(pending);
    await tester.pumpAndSettle();
    expect(controller.model.contactById(contact.id)!.localName, 'Alias');
  });

  testWidgets('editing a contact writes its node name, local name and flags', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (controller, transport) = await _connected();
    final contact = controller.model.contactById('010203040506')!;

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactEditPage(controller: controller, contact: contact),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Renamed node');
    await tester.enterText(find.byType(TextField).at(1), 'Renamed');
    await tester.tap(
      find.widgetWithText(SwitchListTile, Strings.favouriteLabel),
    );
    await tester.tap(
      find.widgetWithText(SwitchListTile, Strings.pathUnknownLabel),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'aabb');
    await tester.tap(find.widgetWithText(FilledButton, Strings.saveAction));
    await tester.pumpAndSettle();

    final sent = transport.sent
        .where((Uint8List f) => f[0] == Command.addUpdateContact)
        .single;
    final expected = Commands.addUpdateContact(
      Contact(
        pubkey: Uint8List.fromList(List<int>.generate(32, (int i) => i + 1)),
        type: 1,
        flags: 0x01,
        outPathLen: 0x02,
        outPath: _paddedPath('aabb'),
        name: 'Renamed node',
        lastAdvertTimestamp: 5,
        latE6: 0,
        lonE6: 0,
        lastmod: 5,
      ),
      includeLastmod: false,
    ).encode();
    expect(sent, expected);

    final updated = controller.model.contactById('010203040506')!;
    expect(updated.name, 'Renamed node');
    expect(updated.advertName, 'drifty');
    expect(updated.localName, 'Renamed');
    expect(updated.favourite, isTrue);
    expect(updated.outPathLen, 0x02);
    expect(updated.outPathHex, 'aabb');
    expect(updated.pathLabel, 'Path: Direct · 2 hops');
  });

  testWidgets('a local-name-only edit sends nothing to the radio', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (controller, transport) = await _connected();
    final contact = controller.model.contactById('010203040506')!;
    final before = transport.sent.length;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactEditPage(controller: controller, contact: contact),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(1), 'Local alias');
    await tester.tap(find.widgetWithText(FilledButton, Strings.saveAction));
    await tester.pumpAndSettle();

    expect(transport.sent.length, before);
    final updated = controller.model.contactById('010203040506')!;
    expect(updated.name, 'drifty');
    expect(updated.advertName, 'drifty');
    expect(updated.localName, 'Local alias');
    expect(updated.displayName, 'Local alias');
  });

  testWidgets('a node-name-only edit writes the radio and keeps the alias', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (controller, transport) = await _connected();
    await controller.setContactLocalName('010203040506', 'Local alias');
    final contact = controller.model.contactById('010203040506')!;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactEditPage(controller: controller, contact: contact),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'falroth');
    await tester.tap(find.widgetWithText(FilledButton, Strings.saveAction));
    await tester.pumpAndSettle();

    final sent = transport.sent
        .where((Uint8List f) => f[0] == Command.addUpdateContact)
        .single;
    expect(
      sent,
      Commands.addUpdateContact(
        Contact(
          pubkey: Uint8List.fromList(List<int>.generate(32, (int i) => i + 1)),
          type: 1,
          flags: 0,
          outPathLen: 0xFF,
          outPath: Uint8List(64),
          name: 'falroth',
          lastAdvertTimestamp: 5,
          latE6: 0,
          lonE6: 0,
          lastmod: 5,
        ),
        includeLastmod: false,
      ).encode(),
    );
    final updated = controller.model.contactById('010203040506')!;
    expect(updated.name, 'falroth');
    expect(updated.advertName, 'drifty');
    expect(updated.localName, 'Local alias');
    expect(controller.model.channelSenderLabel('drifty'), 'Local alias');
  });

  testWidgets('adding a contact by public key writes type, flags and a path', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (controller, transport) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactEditPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    final key = List<int>.generate(
      32,
      (int i) => (i + 1) & 0xFF,
    ).map((int b) => b.toRadixString(16).padLeft(2, '0')).join();
    await tester.enterText(find.byType(TextField).at(0), 'New node');
    await tester.enterText(find.byType(TextField).at(1), key);
    await tester.tap(
      find.widgetWithText(SwitchListTile, Strings.remoteCliLabel),
    );
    await tester.tap(
      find.widgetWithText(SwitchListTile, Strings.pathUnknownLabel),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'aabb');
    await tester.tap(find.widgetWithText(FilledButton, Strings.saveAction));
    await tester.pumpAndSettle();

    final sent = transport.sent
        .where((Uint8List f) => f[0] == Command.addUpdateContact)
        .single;
    final expected = Commands.addUpdateContact(
      Contact(
        pubkey: Uint8List.fromList(
          List<int>.generate(32, (int i) => (i + 1) & 0xFF),
        ),
        type: 1,
        flags: 0x10,
        outPathLen: 0x02,
        outPath: _paddedPath('aabb'),
        name: 'New node',
        lastAdvertTimestamp: 0,
        latE6: 0,
        lonE6: 0,
        lastmod: 0,
      ),
      includeLastmod: false,
    ).encode();
    expect(sent, expected);
  });

  testWidgets('an invalid path length is rejected before sending', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final (controller, transport) = await _connected();
    final contact = controller.model.contactById('010203040506')!;
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactEditPage(controller: controller, contact: contact),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(SwitchListTile, Strings.pathUnknownLabel),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'abc');
    await tester.tap(find.widgetWithText(FilledButton, Strings.saveAction));
    await tester.pumpAndSettle();

    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.addUpdateContact),
      isEmpty,
    );
    expect(find.text(Strings.invalidValue), findsOneWidget);
  });
}
