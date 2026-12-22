import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshbase/app/theme/meshbase_theme.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/app_store.dart';
import 'package:meshbase/core/chat_message.dart';
import 'package:meshbase/core/delivery_status_display.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshbase/core/strings.dart';
import 'package:meshbase/features/chats/chat_thread_page.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures.dart';
import 'radio_controller_test.dart' show le32, scriptedTransport;

Widget _app(Widget home) =>
    MaterialApp(theme: MeshbaseTheme.dark(), home: home);

DateTime _todayAt(int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour, minute);
}

Future<void> _settle([int milliseconds = 40]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

Future<AppStore> _store() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppStore.schemaVersion,
      onCreate: (Database db, int version) => AppStore.createSchema(db),
    ),
  );
  return AppStore(db);
}

/// `PACKET_CONTACT_MSG_RECV_V3` (0x10) per MyMesh.cpp:427-454 at
/// companion-v1.19.0: SNR byte, two reserved bytes, 6-byte pubkey prefix,
/// path_len, text type, timestamp u32 LE, text. The prefix matches the
/// scripted contact id 010203040506.
List<int> _v3ContactFrame({
  int snrByte = 0x10,
  int pathLength = 0x02,
  String text = 'v3 direct',
  int timestamp = 1700000000,
}) => <int>[
  0x10,
  snrByte,
  0,
  0,
  1,
  2,
  3,
  4,
  5,
  6,
  pathLength,
  0,
  ...le32(timestamp),
  ...text.codeUnits,
];

/// `PACKET_CONTACT_MSG_RECV` (0x07) legacy: no SNR byte, path_len 0xFF means
/// direct route on receive.
List<int> _legacyContactFrame({
  String text = 'legacy direct',
  int timestamp = 1700000000,
}) => <int>[
  0x07,
  1,
  2,
  3,
  4,
  5,
  6,
  0xFF,
  0,
  ...le32(timestamp),
  ...text.codeUnits,
];

/// `PACKET_CHANNEL_MSG_RECV_V3` (0x11) per MyMesh.cpp:545-566: SNR byte, two
/// reserved bytes, channel index, path_len, text type, timestamp, text.
List<int> _v3ChannelFrame({
  int snrByte = 0x0C,
  int pathLength = 0x41,
  String text = 'anne: v3 channel',
  int timestamp = 1700000001,
}) => <int>[
  0x11,
  snrByte,
  0,
  0,
  0,
  pathLength,
  0,
  ...le32(timestamp),
  ...text.codeUnits,
];

/// `PACKET_CHANNEL_DATA_RECV` (0x1B) per MyMesh.cpp:588-612: SNR byte, two
/// reserved bytes, channel index, path_len, data type u16 LE, length, payload.
List<int> _channelDataFrame({
  int snrByte = 0x08,
  int pathLength = 0x82,
  int dataType = 0x1234,
  List<int> payload = const <int>[0xDE, 0xAD],
}) => <int>[
  0x1B,
  snrByte,
  0,
  0,
  0,
  pathLength,
  dataType & 0xFF,
  (dataType >> 8) & 0xFF,
  payload.length,
  ...payload,
];

void main() {
  sqfliteFfiInit();

  group('message metadata', () {
    test(
      'receive path_len decodes by the firmware encoding and keeps 0xFF direct',
      () {
        expect(decodeIncomingPathLength(0xFF), 0xFF);
        expect(decodeIncomingPathLength(0xC0), isNull);
        expect(decodeIncomingPathLength(0x02), 0x02);

        ChatMessageView message(int? pathLength) => ChatMessageView(
          id: 'path',
          text: 'x',
          isOutbound: false,
          time: DateTime(2026, 1, 1),
          pathLength: pathLength,
        );

        final twoHops = message(0x02);
        expect(twoHops.pathHopCount, 2);
        expect(twoHops.pathHashSize, 1);
        expect(twoHops.hasPathMetadata, isTrue);

        final oneHopTwoBytes = message(0x41);
        expect(oneHopTwoBytes.pathHopCount, 1);
        expect(oneHopTwoBytes.pathHashSize, 2);

        final twoHopsThreeBytes = message(0x82);
        expect(twoHopsThreeBytes.pathHopCount, 2);
        expect(twoHopsThreeBytes.pathHashSize, 3);

        final direct = message(0xFF);
        expect(direct.pathHopCount, isNull);
        expect(direct.pathHashSize, isNull);
        expect(direct.hasPathMetadata, isFalse);
        expect(message(null).hasPathMetadata, isFalse);
      },
    );

    test(
      'drained V3 and channel-data metadata reaches model and store',
      () async {
        final store = await _store();
        final model = testModel();
        final controller = RadioController(model, store: store);
        final transport = scriptedTransport();
        await controller.attach(transport);

        var step = 0;
        transport.onSend = (Uint8List frame) {
          if (frame[0] != Command.syncNextMessage) return;
          step++;
          switch (step) {
            case 1:
              transport.emit(_v3ContactFrame());
            case 2:
              transport.emit(_v3ChannelFrame());
            case 3:
              transport.emit(_channelDataFrame());
            case 4:
              transport.emit(_legacyContactFrame());
            default:
              transport.emit(<int>[0x0A]);
          }
        };
        transport.emit(<int>[PushCode.messagesWaiting]);
        await _settle();

        final direct = model
            .messagesFor('contact:010203040506')
            .lastWhere((m) => m.text == 'v3 direct');
        expect(direct.frameSenderPrefix, '010203040506');
        expect(direct.snr, 4.0);
        expect(direct.pathLength, 0x02);
        expect(direct.pathHopCount, 2);
        expect(direct.pathHashSize, 1);

        final legacy = model
            .messagesFor('contact:010203040506')
            .lastWhere((m) => m.text == 'legacy direct');
        expect(legacy.snr, isNull);
        expect(legacy.pathLength, 0xFF);
        expect(legacy.hasPathMetadata, isFalse);

        final channel = model
            .messagesFor('channel:0')
            .lastWhere((m) => m.text == 'v3 channel');
        expect(channel.senderName, 'anne');
        expect(channel.snr, 3.0);
        expect(channel.pathLength, 0x41);
        expect(channel.pathHopCount, 1);
        expect(channel.pathHashSize, 2);

        final data = model
            .messagesFor('channel:0')
            .lastWhere((m) => m.text.startsWith('[data 0x1234]'));
        expect(data.snr, 2.0);
        expect(data.pathLength, 0x82);
        expect(data.pathHopCount, 2);
        expect(data.pathHashSize, 3);

        final stored = await store.loadThreads();
        final storedDirect = stored['contact:010203040506']!.lastWhere(
          (m) => m.text == 'v3 direct',
        );
        expect(storedDirect.snr, 4.0);
        expect(storedDirect.pathLength, 0x02);
        expect(storedDirect.ackTripTimeMs, isNull);
        final storedLegacy = stored['contact:010203040506']!.lastWhere(
          (m) => m.text == 'legacy direct',
        );
        expect(storedLegacy.snr, isNull);
        expect(storedLegacy.pathLength, 0xFF);
        final storedChannel = stored['channel:0']!.lastWhere(
          (m) => m.text == 'v3 channel',
        );
        expect(storedChannel.snr, 3.0);
        expect(storedChannel.pathLength, 0x41);
        final storedData = stored['channel:0']!.lastWhere(
          (m) => m.text.startsWith('[data 0x1234]'),
        );
        expect(storedData.snr, 2.0);
        expect(storedData.pathLength, 0x82);

        await controller.disconnect();
        await store.close();
      },
    );

    test('handshake-drained V3 metadata survives a restore', () async {
      final store = await _store();
      final transport = scriptedTransport();
      final base = transport.onSend!;
      var step = 0;
      transport.onSend = (Uint8List frame) {
        if (frame[0] != Command.syncNextMessage) {
          base(frame);
          return;
        }
        step++;
        if (step == 1) {
          transport.emit(_v3ChannelFrame());
        } else {
          transport.emit(<int>[0x0A]);
        }
      };

      final model = AppModel();
      final controller = RadioController(model, store: store);
      await controller.attach(transport);
      final received = model.messagesFor('channel:0').single;
      expect(received.text, 'v3 channel');
      expect(received.snr, 3.0);
      expect(received.pathLength, 0x41);
      await controller.disconnect();

      final restoredModel = AppModel();
      final restored = RadioController(restoredModel, store: store);
      expect(await restored.restore(), isTrue);
      final reloaded = restoredModel.messagesFor('channel:0').single;
      expect(reloaded.text, 'v3 channel');
      expect(reloaded.snr, 3.0);
      expect(reloaded.pathLength, 0x41);
      await store.close();
    });
  });

  group('message info card', () {
    testWidgets(
      'shows phone arrival independently of sender clock and UTF-8 text size',
      (tester) async {
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:x',
              title: 'Field',
              isChannel: false,
              messages: [
                ChatMessageView(
                  id: 'sample',
                  text: 'Go 👍',
                  isOutbound: false,
                  time: _todayAt(11, 00),
                  receivedAt: _todayAt(12, 34).add(const Duration(seconds: 7)),
                ),
              ],
            ),
          ),
        );
        await tester.longPress(find.text('Go 👍'));
        await tester.pumpAndSettle();
        expect(find.text('Received on this phone'), findsOneWidget);
        expect(find.textContaining('12:34:07'), findsOneWidget);
        expect(find.text('7 bytes'), findsOneWidget);
      },
    );
    testWidgets(
      'an unmatched envelope prefix is shown as sender, without claiming a '
      'radio contact',
      (tester) async {
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: strings.unknownNode,
              isChannel: false,
              contactExists: false,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'unmatched',
                  text: 'Who sent this?',
                  isOutbound: false,
                  time: _todayAt(12, 42),
                  frameSenderPrefix: 'aa11bb22cc33',
                ),
              ],
            ),
          ),
        );
        await tester.longPress(find.text('Who sent this?'));
        await tester.pumpAndSettle();
        expect(find.text(strings.messageInfoFromLabel), findsOneWidget);
        expect(find.text('aa11bb22cc33'), findsOneWidget);
        expect(
          find.text(strings.messageInfoFrameSenderProvenance),
          findsOneWidget,
        );
        expect(find.text(strings.messageInfoDirectProvenance), findsNothing);
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(strings.unknownNode),
          ),
          findsNothing,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('a contact-backed thread labels its provenance and title', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'Falroth',
            isChannel: false,
            contactExists: true,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'matched',
                text: 'Known sender',
                isOutbound: false,
                time: _todayAt(12, 43),
              ),
              ChatMessageView(
                id: 'matched-fallback',
                text: 'Matched second message',
                isOutbound: true,
                status: MessageStatus.sent,
                time: _todayAt(12, 43),
              ),
            ],
          ),
        ),
      );
      await tester.longPress(find.text('Known sender'));
      await tester.pumpAndSettle();
      expect(find.text(strings.messageInfoFromLabel), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Falroth'),
        ),
        findsOneWidget,
      );
      expect(find.text(strings.messageInfoDirectProvenance), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Matched second message'));
      await tester.pumpAndSettle();
      expect(find.text(strings.messageInfoToLabel), findsOneWidget);
      expect(find.text(strings.messageInfoDirectProvenance), findsOneWidget);
    });

    testWidgets('an unresolved recipient uses no contact or thread title', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: strings.unknownNode,
            isChannel: false,
            contactExists: false,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'unmatched-out',
                text: 'No recipient contact',
                isOutbound: true,
                status: MessageStatus.sent,
                time: _todayAt(12, 44),
              ),
            ],
          ),
        ),
      );
      await tester.longPress(find.text('No recipient contact'));
      await tester.pumpAndSettle();
      expect(find.text(strings.messageInfoToLabel), findsOneWidget);
      expect(find.text(strings.messageInfoUnknownRecipient), findsOneWidget);
      expect(
        find.text(strings.messageInfoUnresolvedRecipientProvenance),
        findsOneWidget,
      );
      expect(find.text(strings.messageInfoDirectProvenance), findsNothing);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(strings.unknownNode),
        ),
        findsNothing,
      );
    });

    testWidgets('direct-route 0xFF is reported and an inbound has no attempt', (
      tester,
    ) async {
      final time = _todayAt(12, 20);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'contact:drifty',
            title: 'drifty',
            isChannel: false,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'direct-route',
                text: 'direct route hello',
                isOutbound: false,
                time: time,
                pathLength: 0xFF,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.longPress(find.text('direct route hello'));
      await tester.pumpAndSettle();

      expect(find.text(strings.messageInfoPathDirect), findsOneWidget);
      expect(
        find.text(strings.messageInfoPathDirectProvenance),
        findsOneWidget,
      );
      expect(find.text(strings.messageInfoPathUnavailable), findsNothing);
      expect(find.text(strings.messageInfoAttemptLabel), findsNothing);
      expect(find.text('0'), findsNothing);
    });

    testWidgets(
      'info card scrolls without overflow in a short large-text view',
      (tester) async {
        tester.view.physicalSize = const Size(360, 360);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final time = _todayAt(12, 25);
        const longText =
            'a long message preview that needs several lines when the info card '
            'uses large text and the window is short';
        await tester.pumpWidget(
          MaterialApp(
            theme: MeshbaseTheme.dark(),
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'short-card',
                  text: longText,
                  isOutbound: true,
                  status: MessageStatus.failed,
                  time: time,
                  attempt: 2,
                  snr: 4.0,
                  pathLength: 0x02,
                  ackTripTimeMs: 321,
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        final bubbleGesture = tester.widget<GestureDetector>(
          find
              .ancestor(
                of: find.text(longText),
                matching: find.byType(GestureDetector),
              )
              .first,
        );
        bubbleGesture.onLongPress!();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(strings.copyAction), findsOneWidget);
        // Outbound messages have no received SNR or incoming path metadata.
        expect(find.text(strings.messageInfoSnrLabel), findsNothing);
        expect(find.text(strings.messageInfoPathLabel), findsNothing);
        expect(find.text(strings.messageInfoAttemptLabel), findsOneWidget);
        expect(find.text(strings.messageInfoAttemptValue(3)), findsOneWidget);
      },
    );

    testWidgets(
      'long-press opens a compact card with truthful received metadata in '
      'both display modes and Not reported for absent fields',
      (tester) async {
        final time = _todayAt(12, 34);
        final message = ChatMessageView(
          id: 'v3',
          text: 'v3 hello',
          isOutbound: false,
          time: time,
          snr: 4.0,
          pathLength: 0x02,
        );
        for (final display in DeliveryStatusDisplay.values) {
          await tester.pumpWidget(
            _app(
              ChatThreadPage(
                key: ValueKey<String>(display.storageKey),
                threadKey: 'contact:drifty',
                title: 'Falroth',
                isChannel: false,
                deliveryStatusDisplay: display,
                contactExists: true,
                messages: <ChatMessageView>[message],
              ),
            ),
          );
          await tester.pump();
          await tester.longPress(find.text('v3 hello'));
          await tester.pumpAndSettle();

          expect(find.byType(BottomSheet), findsOneWidget);
          expect(
            tester.getSize(find.byType(BottomSheet)).height,
            lessThan(600),
            reason: 'the info card is a compact sheet, not a full screen',
          );
          expect(find.text(strings.messageInfoTimeLabel), findsOneWidget);
          expect(find.text('${formatDayLabel(time)} · 12:34'), findsOneWidget);
          expect(find.text(strings.messageInfoStatusLabel), findsOneWidget);
          expect(find.text(strings.messageInfoAttemptLabel), findsNothing);
          expect(find.text('From'), findsOneWidget);
          expect(find.text('Falroth'), findsWidgets);
          expect(find.text(strings.messageInfoSnrLabel), findsOneWidget);
          expect(find.text(strings.messageInfoSnrValue(4.0)), findsOneWidget);
          expect(find.text(strings.messageInfoSnrProvenance), findsOneWidget);
          expect(find.text(strings.messageInfoPathLabel), findsOneWidget);
          expect(
            find.text(strings.messageInfoPathValue(2, 1, 0x02)),
            findsOneWidget,
          );
          expect(find.text(strings.messageInfoPathProvenance), findsOneWidget);
          expect(find.text(strings.messageInfoAckTripLabel), findsOneWidget);
          expect(
            find.text(strings.messageInfoAckTripUnavailable),
            findsOneWidget,
          );
          expect(find.text(strings.notReported), findsNWidgets(2));
          expect(find.text('321 ms'), findsNothing);
          expect(find.text('Delivered'), findsNothing);
          expect(find.text('Read'), findsNothing);
          expect(find.text(strings.copyAction), findsOneWidget);
          expect(find.text(strings.retrySendAction), findsNothing);
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      'ACK trip time appears only for a direct acknowledged message that has '
      'a radio-reported value',
      (tester) async {
        final time = _todayAt(13, 0);
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              contactExists: true,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'ack',
                  text: 'acked message',
                  isOutbound: true,
                  status: MessageStatus.acknowledged,
                  time: time,
                  attempt: 2,
                  ackTripTimeMs: 321,
                ),
                ChatMessageView(
                  id: 'old-ack',
                  text: 'old ack',
                  isOutbound: true,
                  status: MessageStatus.acknowledged,
                  time: time.add(const Duration(minutes: 1)),
                ),
                ChatMessageView(
                  id: 'sent',
                  text: 'sent message',
                  isOutbound: true,
                  status: MessageStatus.sent,
                  time: time.add(const Duration(minutes: 2)),
                  ackTripTimeMs: 999,
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        await tester.longPress(find.text('acked message'));
        await tester.pumpAndSettle();
        expect(find.text('321 ms'), findsOneWidget);
        expect(find.text(strings.messageInfoAckTripProvenance), findsOneWidget);
        expect(find.text(strings.messageInfoAckTripUnavailable), findsNothing);
        expect(find.text(strings.messageInfoAttemptValue(3)), findsOneWidget);
        expect(find.text('To'), findsOneWidget);
        expect(find.text('Delivered'), findsNothing);
        expect(find.text('Read'), findsNothing);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.longPress(find.text('old ack'));
        await tester.pumpAndSettle();
        expect(find.text('321 ms'), findsNothing);
        expect(
          find.text(strings.messageInfoAckTripUnavailable),
          findsOneWidget,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.longPress(find.text('sent message'));
        await tester.pumpAndSettle();
        expect(find.text('999 ms'), findsNothing);
        expect(
          find.text(strings.messageInfoAckTripUnavailable),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'channel card shows the claimed sender and never claims a recipient ACK',
      (tester) async {
        final time = _todayAt(14, 0);
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'channel:public',
              title: '# public',
              isChannel: true,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'channel-in',
                  text: 'hello channel',
                  isOutbound: false,
                  senderName: 'claimed-anna',
                  time: time,
                  snr: 3.0,
                  pathLength: 0x41,
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.longPress(find.text('hello channel'));
        await tester.pumpAndSettle();

        expect(find.text('claimed-anna'), findsWidgets);
        expect(
          find.text(strings.messageInfoClaimedSenderProvenance),
          findsOneWidget,
        );
        expect(find.text(strings.messageInfoChannelNoAck), findsOneWidget);
        expect(
          find.text(strings.messageInfoChannelStatusProvenance),
          findsNothing,
        );
        expect(find.text(strings.messageInfoAckTripLabel), findsOneWidget);
        expect(
          find.text(strings.messageInfoAckTripUnavailable),
          findsOneWidget,
        );
        expect(find.text(strings.messageInfoSnrValue(3.0)), findsOneWidget);
        expect(
          find.text(strings.messageInfoPathValue(1, 2, 0x41)),
          findsOneWidget,
        );
        expect(find.text('Delivered'), findsNothing);
        expect(find.text('Read'), findsNothing);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              key: const ValueKey<String>('channel-out'),
              threadKey: 'channel:public',
              title: '# public',
              isChannel: true,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'channel-out',
                  text: 'my channel message',
                  isOutbound: true,
                  status: MessageStatus.sent,
                  time: time.add(const Duration(minutes: 1)),
                  ackTripTimeMs: 555,
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.longPress(find.text('my channel message'));
        await tester.pumpAndSettle();
        expect(find.text(strings.messageInfoYou), findsOneWidget);
        expect(
          find.text(strings.messageInfoChannelStatusProvenance),
          findsOneWidget,
        );
        expect(
          find.text(strings.messageInfoAckTripUnavailable),
          findsOneWidget,
        );
        expect(find.text('555 ms'), findsNothing);
      },
    );

    testWidgets('CLI card never shows an ACK trip time or recipient claim', (
      tester,
    ) async {
      final time = _todayAt(15, 0);
      await tester.pumpWidget(
        _app(
          ChatThreadPage(
            threadKey: 'cli:north-repeater',
            title: 'North repeater · CLI',
            isChannel: false,
            isCli: true,
            messages: <ChatMessageView>[
              ChatMessageView(
                id: 'cli',
                text: 'ver',
                isOutbound: true,
                status: MessageStatus.sent,
                txtType: 3,
                time: time,
                ackTripTimeMs: 321,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.longPress(find.text('ver'));
      await tester.pumpAndSettle();

      expect(find.text('321 ms'), findsNothing);
      expect(find.text(strings.messageInfoAckTripUnavailable), findsOneWidget);
      expect(find.text(strings.messageInfoCliStatusProvenance), findsOneWidget);
      expect(find.text('Delivered'), findsNothing);
      expect(find.text('Read'), findsNothing);
    });

    testWidgets(
      'outbound details omit received-only metadata and count attempts in words',
      (tester) async {
        final time = _todayAt(15, 30);
        await tester.pumpWidget(
          _app(
            ChatThreadPage(
              threadKey: 'contact:drifty',
              title: 'drifty',
              isChannel: false,
              contactExists: true,
              messages: <ChatMessageView>[
                ChatMessageView(
                  id: 'first-try',
                  text: 'first try',
                  isOutbound: true,
                  status: MessageStatus.sent,
                  time: time,
                  attempt: 0,
                ),
                ChatMessageView(
                  id: 'second-try',
                  text: 'second try',
                  isOutbound: true,
                  status: MessageStatus.sent,
                  time: time.add(const Duration(minutes: 1)),
                  attempt: 1,
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        await tester.longPress(find.text('first try'));
        await tester.pumpAndSettle();
        expect(find.text('Tried once'), findsOneWidget);
        expect(find.text(strings.messageInfoSnrLabel), findsNothing);
        expect(find.text(strings.messageInfoPathLabel), findsNothing);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.longPress(find.text('second try'));
        await tester.pumpAndSettle();
        expect(find.text('Tried 2 times'), findsOneWidget);
        expect(find.text(strings.messageInfoSnrLabel), findsNothing);
        expect(find.text(strings.messageInfoPathLabel), findsNothing);
      },
    );

    test('provenance captions are plain and keep their honesty caveats', () {
      final captions = <String>[
        strings.messageInfoClaimedSenderProvenance,
        strings.messageInfoChannelOutboundProvenance,
        strings.messageInfoDirectProvenance,
        strings.messageInfoSenderPrefixProvenance,
        strings.messageInfoFrameSenderProvenance,
        strings.messageInfoSnrProvenance,
        strings.messageInfoSnrUnavailable,
        strings.messageInfoPathProvenance,
        strings.messageInfoPathDirect,
        strings.messageInfoPathDirectProvenance,
        strings.messageInfoPathUnavailable,
        strings.messageInfoAckTripProvenance,
        strings.messageInfoAckTripUnavailable,
        strings.messageInfoStatusAcknowledgedProvenance,
        strings.messageInfoChannelStatusProvenance,
        strings.messageInfoCliStatusProvenance,
      ].join(' ');
      for (final term in <String>[
        'path_len',
        'V3',
        'SEND_CONFIRMED',
        '0xFF',
        'host frame',
      ]) {
        expect(captions, isNot(contains(term)), reason: term);
      }
      expect(
        strings.messageInfoStatusAcknowledgedProvenance,
        contains('not a read receipt'),
      );
      expect(
        deliveryStatusSemantics(MessageStatus.acknowledged),
        contains('not a read receipt'),
      );
      expect(
        strings.messageInfoSenderPrefixProvenance,
        contains('not proof of identity'),
      );
      expect(
        strings.messageInfoClaimedSenderProvenance,
        contains('not verified'),
      );
      expect(strings.messageInfoSnrProvenance, contains('this radio'));
    });
  });
}
