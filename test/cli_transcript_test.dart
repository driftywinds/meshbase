import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/cli_transcript_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'radio_controller_test.dart' show scriptedTransport;

List<int> le32(int value) => <int>[
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
];

List<int> contactMessageFrame(int textType, String text) => <int>[
  0x07,
  ...List<int>.generate(6, (int i) => i + 1),
  0xFF,
  textType,
  ...le32(123),
  ...text.codeUnits,
];

void main() {
  testWidgets(
    'CLI commands are typed 3, replies land in the CLI thread, and login gates the composer',
    (tester) async {
      final model = AppModel();
      final controller = RadioController(model);
      final transport = scriptedTransport();
      final base = transport.onSend!;
      var armed = false;
      var drained = false;
      transport.onSend = (Uint8List frame) {
        if (frame[0] == Command.sendTextMessage) {
          armed = true;
          transport.emit(<int>[0x06, 0, ...le32(0), ...le32(0)]);
          transport.emit(<int>[PushCode.messagesWaiting]);
        } else if (frame[0] == Command.syncNextMessage) {
          if (armed && !drained) {
            drained = true;
            transport.emit(contactMessageFrame(1, 'Uptime: 10s'));
          } else {
            transport.emit(<int>[0x0A]);
          }
        } else {
          base(frame);
        }
      };
      await controller.attach(transport);

      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: CliTranscriptPage(
            model: model,
            contactId: '010203040506',
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(Strings.cliNeedsLogin), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      transport.emit(<int>[
        PushCode.loginSuccess,
        1,
        ...List<int>.generate(6, (int i) => i + 1),
        ...le32(0),
        1,
        1,
      ]);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      final send = find.widgetWithText(TextButton, Strings.sendAction);
      expect(tester.getSize(send).height, greaterThanOrEqualTo(48));
      await tester.tapAt(tester.getRect(send).bottomLeft + const Offset(2, 2));
      await tester.pump();
      expect(model.messagesFor('cli:010203040506'), isEmpty);

      await tester.enterText(find.byType(TextField), 'ver');
      await tester.pump();
      await tester.tap(find.text(Strings.sendAction));
      await tester.pumpAndSettle();

      final sent = transport.sent.firstWhere(
        (Uint8List f) => f[0] == Command.sendTextMessage,
      );
      expect(sent[1], 3);
      final cliThread = model.messagesFor('cli:010203040506');
      expect(cliThread, hasLength(2));
      expect(cliThread.first.text, 'ver');
      expect(cliThread.first.txtType, 3);
      expect(cliThread.last.text, 'Uptime: 10s');
      expect(cliThread.last.txtType, 1);
      expect(model.messagesFor('contact:010203040506'), isEmpty);
      expect(find.text('> ver'), findsOneWidget);
      expect(find.text('Uptime: 10s'), findsOneWidget);
    },
  );
}
