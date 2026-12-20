import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshbase/features/chats/cli_transcript_page.dart';
import 'package:meshbase/features/chats/thread_route.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';

import 'radio_controller_test.dart' show scriptedTransport;

const _cliThread = 'cli:010203040506';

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

  testWidgets('CLI transcript enforces the UTF-8 160-byte budget', (
    tester,
  ) async {
    final model = AppModel();
    final controller = RadioController(model);
    final transport = scriptedTransport();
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
    transport.emit(<int>[
      PushCode.loginSuccess,
      1,
      ...List<int>.generate(6, (int i) => i + 1),
      ...le32(0),
      1,
      1,
    ]);
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expect(field, findsOneWidget);

    // The standalone CLI control enforces the 160-byte firmware text budget.
    await tester.enterText(field, 'ver');
    await tester.pump();
    expect(
      find.text(Strings.messageByteCounter(3, maxTextLength)),
      findsOneWidget,
    );

    // 157 ASCII + 🛰 (4 UTF-8 bytes) = 161 bytes: over budget, send disabled
    // and the draft is left untouched rather than truncated.
    final tooLong = '${'a' * 157}🛰';
    await tester.enterText(field, tooLong);
    await tester.pump();
    expect(find.text(Strings.bytesOverShorten(1)), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, Strings.sendAction),
          )
          .onPressed,
      isNull,
    );
    expect(model.messagesFor('cli:010203040506'), isEmpty);
    expect(tester.widget<TextField>(field).controller!.text, tooLong);

    // Exactly 160 UTF-8 bytes fit and are sent whole.
    final fits = '${'a' * 156}🛰';
    expect(utf8.encode(fits).length, maxTextLength);
    await tester.enterText(field, fits);
    await tester.pump();
    expect(
      find.text(Strings.messageByteCounter(maxTextLength, maxTextLength)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, Strings.sendAction),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'ThreadRoute CLI transcript uses its own 160-byte budget wording',
    (tester) async {
      final model = AppModel(
        device: const RadioDevice(
          name: 'Heltec V3',
          firmware: 'v1.19.0',
          nodeName: 'drifty',
          publicKeyHex: 'e6700e82faa3b1c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7cc',
          channelSlots: 1,
          contactCap: 100,
          freqKhz: 867200,
          bwHz: 62500,
          sf: 7,
          cr: 5,
          txPowerDbm: 22,
          batteryMv: 4150,
          storageUsedKb: 128,
          storageTotalKb: 2048,
          pathHashMode: 0,
        ),
        contacts: const <ContactView>[
          ContactView(
            id: '010203040506',
            name: 'Repeater',
            type: ContactType.repeater,
            publicKeyHex: '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20',
          ),
        ],
      );
      final radio = RadioController(model);
      final transport = scriptedTransport();
      await radio.attach(transport);
      transport.emit(<int>[
        PushCode.loginSuccess,
        1,
        ...List<int>.generate(6, (int i) => i + 1),
        ...le32(0),
        1,
        1,
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: MeshbaseTheme.dark(),
          home: ThreadRoute(
            model: model,
            threadKey: _cliThread,
            controller: radio,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<ChatThreadPage>(find.byType(ChatThreadPage)).onRetry,
        isNull,
      );
      expect(
        tester.widget<ChatThreadPage>(find.byType(ChatThreadPage)).isCli,
        isTrue,
      );
      await tester.enterText(find.byType(TextField), 'ver');
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.text(Strings.messageByteCounter(3, maxTextLength)),
        findsOneWidget,
      );
      final semantics = tester.ensureSemantics();
      expect(tester.getSemantics(find.byType(EditableText)), isNotNull);
      expect(
        find.bySemanticsLabel(RegExp('CLI commands allow 160 bytes')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Direct messages allow')),
        findsNothing,
      );
      semantics.dispose();
    },
  );
}
