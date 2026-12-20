import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/channel_qr.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/contacts/contact_qr_page.dart';
import 'package:meshbase/features/settings/channels_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'menu_helpers.dart' show mockSecureDisplay;
import 'radio_controller_test.dart' show channelInfoFrame, scriptedTransport;

void main() {
  // Official docs/qr_codes.md example, companion-v1.19.0.
  const secret = '8b3387e9c5cdea6ac9e5edbaa115cd72';
  const url = 'meshcore://channel/add?name=Public&secret=$secret';
  test('official URL and encoded names round-trip with optional scope', () {
    expect(ChannelQr.parse(url)!.encode(), url);
    const name = '#北 + &?';
    final parsed = ChannelQr.parse(
      ChannelQr.fromFields(name, secret, regionScope: 'North & West')!.encode(),
    )!;
    expect(parsed.name, name);
    expect(parsed.regionScope, 'North & West');
    expect(parsed.secretHex, secret);
  });
  test('reject invalid keys, wrong link types, ambiguous queries and invalid names', () {
    for (final value in [
      '$url&secret=$secret',
      url.replaceFirst('Public', ''),
      url.replaceFirst('Public', '%00'),
      url.replaceFirst('Public', '北' * 11),
      url.replaceFirst('channel', 'contact'),
      url.replaceFirst(secret, '0' * 32),
      url.replaceFirst(secret, 'a' * 30),
      url.replaceFirst(secret, 'Z' * 32),
      'https://channel/add?name=Public&secret=$secret',
    ]) {
      expect(ChannelQr.parse(value), isNull);
    }
  });
  testWidgets(
    'saved channel QR matches the radio and requires reauthentication',
    (tester) async {
      final calls = mockSecureDisplay();
      final controller = RadioController(AppModel());
      await controller.attach(scriptedTransport());
      addTearDown(controller.disconnect);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.light(),
          home: ChannelsPage(controller: controller),
        ),
      );
      await tester.tap(find.text('Public'));
      await tester.pumpAndSettle();
      expect(find.byType(ContactQrImage), findsNothing);
      await tester.ensureVisible(find.text(Strings.shareChannelQr));
      await tester.tap(find.text(Strings.shareChannelQr));
      await tester.pumpAndSettle();
      expect(calls.map((e) => e.method), [
        'authenticate',
        'protect',
        'authenticate',
      ]);
      final qr = ChannelQr.parse(
        tester.widget<ContactQrImage>(find.byType(ContactQrImage)).data,
      )!;
      expect(qr.name, 'Public');
      expect(qr.secretHex, '11' * 16);
      expect(find.text(Strings.channelQrWarning), findsOneWidget);
      await tester.tap(find.text(Strings.closeAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.cancelAction));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'unprotect');
    },
  );
  for (final mode in [
    'add',
    'cancel',
    'duplicate',
    'full',
    'changed',
    'unread',
  ]) {
    testWidgets('scan channel: $mode', (tester) async {
      final radio = scriptedTransport(maxChannels: mode == 'full' ? 1 : 2);
      final controller = RadioController(AppModel());
      await controller.attach(radio);
      addTearDown(controller.disconnect);
      final original = radio.onSend!;
      var reads = 0;
      final writes = <List<int>>[];
      radio.onSend = (frame) {
        if (frame.first == Command.setChannel) {
          writes.add(frame);
          radio.emit([PacketCode.ok]);
        } else if (frame.first == Command.getChannel && frame[1] == 1) {
          reads++;
          if (mode == 'unread') {
            radio.emit([PacketCode.error, ErrorCode.illegalArgument]);
            return;
          }
          final occupied = mode == 'changed' && reads > 1;
          radio.emit(
            channelInfoFrame(
              1,
              occupied
                  ? 'Taken'
                  : writes.isEmpty
                  ? ''
                  : 'Field',
              writes.isEmpty
                  ? List.filled(16, 0)
                  : writes.single.sublist(34, 50),
            ),
          );
        } else {
          original(frame);
        }
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ChannelsPage(
            controller: controller,
            scannerBuilder: (context, scan) => TextButton(
              onPressed: () {
                final invite = mode == 'duplicate'
                    ? url
                    : "${url.replaceFirst('Public', 'Field')}&region_scope=West";
                scan(invite);
                scan(invite);
              },
              child: const Text('Simulate scan'),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip(Strings.scanChannelQr));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simulate scan'));
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      expect(find.textContaining(secret), findsNothing);
      if (mode != 'duplicate')
        expect(find.text(Strings.channelQrScope('West')), findsOneWidget);
      await tester.tap(
        mode == 'cancel'
            ? find.text(Strings.cancelAction)
            : find.widgetWithText(FilledButton, Strings.addChannelAction),
      );
      await tester.pumpAndSettle();
      if (mode == 'add') {
        expect(writes.single[1], 1);
        expect(utf8.decode(writes.single.sublist(2, 7)), 'Field');
        expect(hexOf(writes.single.sublist(34, 50)), secret);
        expect(find.text('Field'), findsOneWidget);
      } else {
        expect(writes, isEmpty);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
