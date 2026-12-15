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
import 'radio_controller_test.dart' show scriptedTransport;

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
    expect(find.text(Strings.cliOnlyThreadNotice), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await open('contact:cabin');
    expect(find.text(Strings.roomPostNeedsLogin), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await open('contact:mc-c');
    expect(find.text(Strings.cliOnlyThreadNotice), findsNothing);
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
    expect(find.text(Strings.messageAction), findsNothing);
    expect(find.text(Strings.roomPostNeedsLogin), findsOneWidget);
  });

  testWidgets(
    'repeaters and sensors have no message button but expose login and CLI',
    (tester) async {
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
          publicKeyHex: 'aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11aa11',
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
        expect(find.text(Strings.messageAction), findsNothing);
        expect(find.text(Strings.repeaterManagedNote), findsOneWidget);
        expect(find.text(Strings.loginAction), findsOneWidget);
        expect(find.text(Strings.sendCommandAction), findsOneWidget);
      }
    },
  );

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

    expect(find.text(Strings.contactToolsSection), findsOneWidget);
    await tester.tap(find.text(Strings.telemetryAction));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text('010203'), findsOneWidget);
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
  });
}
