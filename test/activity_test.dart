import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/tools/activity_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'radio_controller_test.dart'
    show contactFrame, scriptedTransport, selfInfoFrame;
import 'test_fonts.dart';

Future<(RadioController, FakeTransport)> _connected() async {
  final controller = RadioController(AppModel());
  final transport = scriptedTransport();
  await controller.attach(transport);
  return (controller, transport);
}

void main() {
  setUpAll(() async {
    await loadRobotoForTests();
    await loadMonospaceForTests();
  });

  test('pushes append to the activity log and emit typed events', () async {
    final (controller, transport) = await _connected();
    final advert = controller.events.firstWhere(
      (RadioEvent e) => e is AdvertReceived,
    );
    final full = controller.events.firstWhere(
      (RadioEvent e) => e is ContactsFull,
    );
    final deleted = controller.events.firstWhere(
      (RadioEvent e) => e is ContactDeleted,
    );

    transport.emit(<int>[
      PushCode.telemetryResponse,
      0,
      ...List<int>.generate(6, (int i) => i + 1),
      1,
      116,
      0x01,
      0xA4,
    ]);
    transport.emit(<int>[PushCode.contactsFull]);
    transport.emit(<int>[
      PushCode.advert,
      ...List<int>.generate(32, (int i) => i + 1),
    ]);
    transport.emit(<int>[
      PushCode.contactDeleted,
      ...List<int>.generate(32, (int i) => i + 1),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect((await advert) as AdvertReceived, isA<AdvertReceived>());
    expect(await full, isA<ContactsFull>());
    expect(await deleted, isA<ContactDeleted>());
    expect(controller.activity.length, greaterThanOrEqualTo(4));
    expect(
      controller.activity.map((RadioActivity a) => a.label).join('\n'),
      contains('Telemetry 010203040506'),
    );
    expect(
      controller.activity.map((RadioActivity a) => a.label).join('\n'),
      contains('Contact table full'),
    );
    await controller.disconnect();
  });

  test('a NEW_ADVERT push reports its own flag', () async {
    final (controller, transport) = await _connected();
    final event = controller.events
        .where((RadioEvent e) => e is AdvertReceived)
        .cast<AdvertReceived>()
        .first;
    final frame = contactFrame().toList()..[0] = PushCode.newAdvert;
    transport.emit(<int>[...frame]);
    final advert = await event;
    expect(advert.isNew, isTrue);
    await controller.disconnect();
  });

  testWidgets('the activity page lists events and clears them', (tester) async {
    final (controller, transport) = await _connected();
    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ActivityPage(controller: controller),
      ),
    );
    expect(find.text(strings.activityEmpty), findsOneWidget);

    transport.emit(<int>[PushCode.contactsFull]);
    await tester.pumpAndSettle();
    expect(find.text(strings.activityEmpty), findsNothing);
    expect(
      find.textContaining(strings.contactsFullNotice.split(';').first),
      findsNothing,
    );
    expect(find.textContaining('Contact table full'), findsOneWidget);

    await tester.tap(find.text(strings.activityClearAction));
    await tester.pumpAndSettle();
    expect(find.text(strings.activityEmpty), findsOneWidget);
  });

  testWidgets(
    'a log RX entry uses one gutter and fits compactly on two lines at 360dp',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final (controller, transport) = await _connected();
      transport.emit(<int>[
        PushCode.logRxData,
        0xF4, // -12 / 4 = -3.00 dB
        0xBE, // -66 dBm
        ...List<int>.filled(12, 0),
      ]);
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ActivityPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      final label = controller.activity.last.label;
      final time = controller.activity.last.time;
      final stamp =
          '${time.hour.toString().padLeft(2, '0')}:'
          '${time.minute.toString().padLeft(2, '0')}:'
          '${time.second.toString().padLeft(2, '0')}';
      expect(
        tester.getTopLeft(find.text(stamp)).dx,
        MeshbaseSpace.gutter + MeshbaseSpace.md,
      );
      expect(label, contains('Log RX'));
      expect(label, contains('12 B'));
      expect(label, contains('-3.00 dB'));
      expect(label, contains('-66 dBm'));
      expect(find.text(label), findsOneWidget);
      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      final lines = editable
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          )
          .map((box) => box.top)
          .toSet()
          .length;
      expect(lines, 2);
      expect(tester.takeException(), isNull);
      await tester.runAsync(controller.disconnect);
    },
  );

  test('self info names the board maximum TX power', () async {
    final transport = scriptedTransport();
    final controller = RadioController(AppModel());
    await controller.attach(transport);
    expect(controller.model.device!.maxTxPowerDbm, 22);
    expect(selfInfoFrame()[3], 22);
    await controller.disconnect();
  });
}
