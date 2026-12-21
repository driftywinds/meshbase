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
  group('validateRawHexField', () {
    test('names the first non-hex byte, 1-based', () {
      // 36 valid bytes, then 'zz' at byte 37.
      expect(validateRawHexField('${'ab' * 36}zz'), 'Byte 37 is not hex');
      expect(validateRawHexField('01 0G'), 'Byte 2 is not hex');
    });

    test('reports wrong length with the current byte count', () {
      expect(
        validateRawHexField('ab' * 31, exactlyBytes: 32),
        'Need exactly 32 bytes; currently 31',
      );
      expect(validateRawHexField('ab' * 32, exactlyBytes: 32), isNull);
      expect(
        validateRawHexField('010203', minBytes: 4),
        'Need at least 4 bytes; currently 3',
      );
      expect(
        validateRawHexField('ab' * 5, maxBytes: 4),
        'Need at most 4 bytes; currently 5',
      );
      expect(validateRawHexField('abc'), Strings.hexNeedWholeBytes);
      expect(validateRawHexField(''), isNull);
    });

    test('ignores whitespace and exposes compact hex', () {
      expect(validateRawHexField('01 02\n03'), isNull);
      expect(cleanHexOf('01 02\n03'), '010203');
    });
  });

  testWidgets('raw input keeps actions above the keyboard on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (controller, _) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: AdvancedToolsPage(controller: controller),
      ),
    );
    final sign = find.text(Strings.signDataAction);
    await tester.ensureVisible(sign);
    await tester.tap(sign);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 390);
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey<String>('raw-hex-save'));
    expect(save.hitTestable(), findsOneWidget);
    expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(310));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'raw hex field shows a running byte count and keeps the draft on error',
    (tester) async {
      final (controller, _) = await _connected();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: AdvancedToolsPage(controller: controller),
        ),
      );
      await tester.tap(find.text(Strings.signDataAction));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey<String>('raw-hex-field'));
      expect(find.textContaining('0 bytes'), findsOneWidget);
      await tester.enterText(field, 'ab' * 36);
      await tester.pump();
      expect(find.textContaining('36 bytes'), findsOneWidget);
      await tester.enterText(field, '${'ab' * 36}z1');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('raw-hex-save')));
      await tester.pumpAndSettle();
      expect(find.text('Byte 37 is not hex'), findsOneWidget);
      // The draft is kept, not discarded, and the dialog stays open.
      expect(tester.widget<TextField>(field).controller!.text, endsWith('z1'));
    },
  );

  testWidgets('raw packet won\'t submit a frame that has to be chunked', (
    tester,
  ) async {
    final (controller, transport) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: AdvancedToolsPage(controller: controller),
      ),
    );
    await tester.tap(find.text(Strings.rawPacketAction));
    await tester.pumpAndSettle();
    await _save(tester, '0');
    // One byte over the full host frame once the priority byte is prepended.
    final packet = List<String>.generate(
      maxFrameSize - 3,
      (_) => '03',
    ).join(' ');
    final over = '01 02 $packet';
    await tester.enterText(
      find.byKey(const ValueKey<String>('raw-hex-field')),
      over,
    );
    await tester.tap(find.byKey(const ValueKey<String>('raw-hex-save')));
    await tester.pumpAndSettle();
    expect(
      find.text(Strings.hexNeedAtMost(maxFrameSize - 2, maxFrameSize - 1)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('raw-hex-field')),
          )
          .controller!
          .text,
      over,
    );
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendRawPacket),
      isEmpty,
    );
  });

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
    // The field reports the exact problem and keeps the draft open.
    expect(find.text(Strings.hexNeedAtLeast(4, 3)), findsOneWidget);
    expect(find.text(Strings.invalidValue), findsNothing);
    expect(find.byKey(const ValueKey<String>('raw-hex-field')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey<String>('raw-hex-field')),
          )
          .controller!
          .text,
      '010203',
    );
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendRawData),
      isEmpty,
    );
    // Cancel out of the kept-open dialog before starting the flow again.
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();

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
    expect(find.text(Strings.hexControlFirstByteBit7), findsOneWidget);
    expect(find.text(Strings.invalidValue), findsNothing);
    expect(find.byKey(const ValueKey<String>('raw-hex-field')), findsOneWidget);
    expect(
      transport.sent.where((Uint8List f) => f[0] == Command.sendControlData),
      isEmpty,
    );

    // Fix the kept-open draft in place: the same dialog sends it.
    await tester.enterText(
      find.byKey(const ValueKey<String>('raw-hex-field')),
      '8001',
    );
    await tester.tap(find.byKey(const ValueKey<String>('raw-hex-save')));
    await tester.pumpAndSettle();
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
