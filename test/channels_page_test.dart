import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/settings/channels_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'radio_controller_test.dart'
    show channelInfoFrame, deviceInfoFrame, scriptedTransport;

void main() {
  testWidgets('edit a channel name and key and add a new channel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
    final base = transport.onSend!;
    String lastName = 'Public';
    int lastIndex = 0;
    List<int> lastSecret = List<int>.filled(16, 0x11);
    transport.onSend = (Uint8List frame) {
      if (frame[0] == Command.setChannel) {
        lastIndex = frame[1];
        lastName = utf8.decode(
          frame.sublist(2, 34).takeWhile((int b) => b != 0).toList(),
        );
        lastSecret = frame.sublist(34, 50);
        transport.emit(<int>[0x00]);
      } else if (frame[0] == Command.getChannel) {
        final index = frame[1];
        final name = index == 0
            ? lastName
            : index == 1 && lastIndex == 1
            ? lastName
            : '';
        transport.emit(channelInfoFrame(index, name, lastSecret));
      } else if (frame[0] == Command.deviceQuery) {
        transport.emit(deviceInfoFrame(maxContactsRaw: 50, maxChannels: 8));
      } else {
        base(frame);
      }
    };
    await controller.attach(transport);

    await tester.pumpWidget(
      MaterialApp(
        theme: MeshbaseTheme.dark(),
        home: ChannelsPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Public'), findsOneWidget);

    // Edit channel 0's name.
    await tester.tap(find.text('Public'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Ops');
    await tester.tap(find.text(Strings.saveAction));
    await tester.pumpAndSettle();

    expect(lastName, 'Ops');
    expect(find.text('Ops'), findsOneWidget);

    // UTF-8 name bytes are counted, not UTF-16 code units: 17 emoji are
    // 34 UTF-8 bytes (17 code units) and are refused before any frame is
    // sent; 16 emoji = 32 bytes stays at the CMD_SET_CHANNEL field limit.
    final nameBefore = transport.sent
        .where((Uint8List frame) => frame[0] == Command.setChannel)
        .length;
    await tester.tap(find.text('Ops'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '😀' * 17);
    await tester.pump();
    await tester.tap(find.text(Strings.saveAction));
    await tester.pump();
    expect(find.text(Strings.invalidChannelName), findsOneWidget);
    expect(
      transport.sent
          .where((Uint8List frame) => frame[0] == Command.setChannel)
          .length,
      nameBefore,
    );
    await tester.tap(find.text(Strings.cancelAction));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Add a new channel on the next free slot.
    await tester.tap(find.byTooltip(Strings.addChannelAction));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Field');
    await tester.tap(find.text(Strings.generateKeyAction));
    await tester.tap(find.text(Strings.saveAction));
    await tester.pumpAndSettle();

    expect(lastIndex, 1);
    expect(lastName, 'Field');
    expect(lastSecret.any((int b) => b != 0), isTrue);
    expect(find.text('Field'), findsOneWidget);

    // A hashtag channel derives its key from the name.
    await tester.tap(find.text('Field'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '#test');
    await tester.tap(find.text(Strings.hashtagKeyAction));
    await tester.pumpAndSettle();
    final derived = tester
        .widget<TextField>(find.byType(TextField).at(1))
        .controller!
        .text;
    expect(
      hashtagChannelKey('#test')
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join(),
      derived,
    );
    await tester.tap(find.text(Strings.saveAction));
    await tester.pumpAndSettle();
    expect(lastName, '#test');
    expect(lastSecret, hashtagChannelKey('#test'));

    // Removing clears the radio slot with an empty name and zero key.
    await tester.tap(find.byTooltip(Strings.removeChannelAction).last);
    await tester.pumpAndSettle();
    expect(find.text(Strings.removeChannelConfirmTitle), findsOneWidget);
    await tester.tap(
      find.widgetWithText(TextButton, Strings.removeChannelAction),
    );
    await tester.pumpAndSettle();
    expect(lastName, '');
    expect(lastSecret, List<int>.filled(16, 0));
    expect(find.text('#test'), findsNothing);
  });
}
