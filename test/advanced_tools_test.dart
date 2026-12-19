import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/app/widgets/result_sheet.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/tools/advanced_tools_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'radio_controller_test.dart' show scriptedTransport;

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

Future<(RadioController, FakeTransport)> _connected() async {
  final controller = RadioController(AppModel());
  final transport = scriptedTransport();
  final base = transport.onSend!;
  transport.onSend = (Uint8List frame) {
    switch (frame[0]) {
      case Command.signStart:
        transport.emit(<int>[0x13, 0, ...le32(8192)]);
      case Command.signData:
      case Command.sendRawData:
      case Command.sendRawPacket:
      case Command.sendControlData:
        transport.emit(<int>[0x00]);
      case Command.signFinish:
        transport.emit(<int>[0x14, ...List<int>.filled(64, 0xAB)]);
      case Command.sendTelemetryRequest:
        if (frame.length == 4) {
          transport.emit(<int>[
            0x8B,
            0,
            ...List<int>.generate(6, (int i) => 0x10 + i),
            1,
            116,
            0x01,
            0xA4,
          ]);
        } else {
          base(frame);
        }
      default:
        base(frame);
    }
  };
  await controller.attach(transport);
  return (controller, transport);
}

Future<void> _save(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.text(Strings.saveAction));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sign data uses SIGN_START/DATA/FINISH and shows the result', (
    tester,
  ) async {
    final (controller, transport) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: AdvancedToolsPage(controller: controller),
      ),
    );
    await tester.tap(find.text(Strings.signDataAction));
    await tester.pumpAndSettle();
    await _save(tester, '0102');

    final ops = transport.sent.map((Uint8List f) => f[0]).toList();
    expect(ops, contains(Command.signStart));
    expect(ops, contains(Command.signData));
    expect(ops, contains(Command.signFinish));
    expect(find.textContaining('ab' * 64), findsWidgets);
    expect(find.byType(ResultSheet), findsOneWidget);
    final copy = find.byKey(const ValueKey<String>('result-copy-all'));
    expect(copy, findsOneWidget);
  });

  testWidgets('raw data validates the payload before sending', (tester) async {
    final (controller, transport) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: AdvancedToolsPage(controller: controller),
      ),
    );
    await tester.tap(find.text(Strings.rawDataAction));
    await tester.pumpAndSettle();
    await _save(tester, 'aabb'); // path
    await tester.pumpAndSettle();
    await _save(tester, '1'); // hash size
    await _save(tester, '010203'); // too short payload
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendRawData),
      isEmpty,
    );

    await tester.tap(find.text(Strings.rawDataAction));
    await tester.pumpAndSettle();
    await _save(tester, 'aabb');
    await _save(tester, '1');
    await _save(tester, '01020304');
    final frame = transport.sent.firstWhere(
      (Uint8List f) => f[0] == Command.sendRawData,
    );
    expect(
      frame,
      Commands.sendRawData(
        pathLenEncoded: 0x02,
        path: <int>[0xaa, 0xbb],
        payload: <int>[1, 2, 3, 4],
      ).encode(),
    );
  });

  testWidgets('control data requires bit 7 on the first byte', (tester) async {
    final (controller, transport) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: AdvancedToolsPage(controller: controller),
      ),
    );
    await tester.tap(find.text(Strings.controlDataAction));
    await tester.pumpAndSettle();
    await _save(tester, '01');
    expect(find.text(Strings.invalidValue), findsOneWidget);
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendControlData),
      isEmpty,
    );

    await tester.tap(find.text(Strings.controlDataAction));
    await tester.pumpAndSettle();
    await _save(tester, '8001');
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendControlData),
      hasLength(1),
    );
  });

  testWidgets('self telemetry shows the decoded battery voltage', (
    tester,
  ) async {
    final (controller, _) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: AdvancedToolsPage(controller: controller),
      ),
    );
    await tester.tap(find.text(Strings.selfTelemetryAction));
    await tester.pumpAndSettle();
    expect(find.textContaining('ch 1 voltage: 4.2 V'), findsOneWidget);
  });
}
