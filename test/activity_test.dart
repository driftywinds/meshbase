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

Future<(RadioController, FakeTransport)> _connected() async {
  final controller = RadioController(AppModel());
  final transport = scriptedTransport();
  await controller.attach(transport);
  return (controller, transport);
}

void main() {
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
    expect(find.text(Strings.activityEmpty), findsOneWidget);

    transport.emit(<int>[PushCode.contactsFull]);
    await tester.pumpAndSettle();
    expect(find.text(Strings.activityEmpty), findsNothing);
    expect(
      find.textContaining(Strings.contactsFullNotice.split(';').first),
      findsNothing,
    );
    expect(find.textContaining('Contact table full'), findsOneWidget);

    await tester.tap(find.text(Strings.activityClearAction));
    await tester.pumpAndSettle();
    expect(find.text(Strings.activityEmpty), findsOneWidget);
  });

  test('self info names the board maximum TX power', () async {
    final transport = scriptedTransport();
    final controller = RadioController(AppModel());
    await controller.attach(transport);
    expect(controller.model.device!.maxTxPowerDbm, 22);
    expect(selfInfoFrame()[3], 22);
    await controller.disconnect();
  });
}
