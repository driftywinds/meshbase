import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:meshbase/features/contacts/contact_detail_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'fixtures.dart';
import 'radio_controller_test.dart' show contactFrame, scriptedTransport;

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

void main() {
  testWidgets('CLI-only nodes and logged-out rooms have no composer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = testModel();
    final controller = RadioController(model);

    Future<void> open(String key) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ThreadRoute(
            model: model,
            threadKey: key,
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open('contact:north-repeater');
    expect(find.text(strings.cliOnlyThreadNotice), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await open('contact:cabin');
    expect(find.text(strings.roomPostNeedsLogin), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await open('contact:mc-c');
    expect(find.text(strings.cliOnlyThreadNotice), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    // A room server shows no Message button until this link has logged in.
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactDetailPage(
          model: model,
          contactId: 'cabin',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(strings.messageAction), findsNothing);
    expect(find.text(strings.roomPostNeedsLogin), findsOneWidget);
  });

  testWidgets('repeaters and sensors hide admin tools until login', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = testModel();
    final controller = RadioController(model);
    model.ensureContact(
      const ContactView(
        id: 'aa11',
        name: 'Sensor',
        type: ContactType.sensor,
        publicKeyHex:
            'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11',
      ),
    );

    Future<void> open(String id) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ContactDetailPage(
            model: model,
            contactId: id,
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final id in <String>['north-repeater', 'aa11']) {
      await open(id);
      expect(find.text(strings.messageAction), findsNothing);
      expect(find.text(strings.repeaterManagedNote), findsOneWidget);
      expect(find.text(strings.loginAction), findsOneWidget);
      expect(find.text(strings.logoutAction), findsNothing);
      expect(find.text(strings.statusAction), findsNothing);
      expect(find.text(strings.cliTranscriptAction), findsNothing);
      expect(find.text(strings.binaryAction), findsNothing);
      expect(find.text(strings.anonAction), findsNothing);
    }
  });

  testWidgets('trace path shows hop SNR and the final leg', (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    var tag = 0;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTracePath) {
        tag = frame[1] | (frame[2] << 8) | (frame[3] << 16) | (frame[4] << 24);
        transport.emit(<int>[0x06, 0, ...le32(tag), ...le32(1000)]);
        transport.emit(<int>[
          PushCode.traceData,
          0,
          2,
          0,
          ...le32(tag),
          ...le32(0x1234),
          0xAA,
          0xBB,
          10,
          20,
          30,
        ]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);
    model.ensureContact(
      const ContactView(
        id: 'aa11aa11aa11',
        name: 'Traced',
        type: ContactType.chat,
        publicKeyHex:
            'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11',
        outPathLen: 0x02,
        outPathHex: 'aabb',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactDetailPage(
          model: model,
          contactId: 'aa11aa11aa11',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.tracePathAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.textContaining('${strings.traceHopsLabel}: 2'), findsOneWidget);
    expect(find.textContaining('SNR to node: 7.50 dB'), findsOneWidget);
  });

  testWidgets('path discovery can be applied to the contact', (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    var applied = false;
    final updatedContact = contactFrame().toList()
      ..[35] = 0x02
      ..[36] = 0x11
      ..[37] = 0x22;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendPathDiscoveryReq) {
        transport.emit(<int>[0x06, 0, ...le32(0x55), ...le32(1000)]);
        transport.emit(<int>[
          PushCode.pathDiscoveryResponse,
          0,
          ...List<int>.generate(6, (int i) => i + 1),
          0x02,
          0x11,
          0x22,
          0x00,
        ]);
      } else if (frame[0] == Command.addUpdateContact) {
        applied = true;
        transport.emit(<int>[0x00]);
      } else if (frame[0] == Command.getContacts && applied) {
        transport.emit(<int>[0x02, 1, 0, 0, 0]);
        transport.emit(updatedContact);
        transport.emit(<int>[0x04, 5, 0, 0, 0]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactDetailPage(
          model: model,
          contactId: '010203040506',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.pathDiscoveryAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    await tester.tap(find.text(strings.applyPathAction));
    await tester.pumpAndSettle();

    final updated = controller.model.contactById('010203040506')!;
    expect(updated.outPathLen, 0x02);
    expect(updated.outPathHex, '1122');
    expect(find.text(strings.pathApplied), findsOneWidget);
  });

  testWidgets('request telemetry waits for the push and shows the data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.sendTelemetryRequest && frame.length >= 36) {
        transport.emit(<int>[0x06, 0, ...le32(0x1234), ...le32(1000)]);
        transport.emit(<int>[
          PushCode.telemetryResponse,
          0,
          ...List<int>.generate(6, (int i) => i + 1),
          0x01,
          0x02,
          0x03,
        ]);
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ContactDetailPage(
          model: model,
          contactId: '010203040506',
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(strings.contactToolsSection), findsOneWidget);
    await tester.tap(find.text(strings.telemetryAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text('010203'), findsOneWidget);
    await tester.tap(find.byTooltip(strings.closeAction));
    await tester.pumpAndSettle();
  });
}
