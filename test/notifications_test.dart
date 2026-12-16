import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/notifications.dart';
import 'package:meshbase/core/radio/radio_controller.dart';
import 'package:meshcore_protocol/meshcore_protocol.dart';
import 'package:meshcore_protocol/testing.dart';

import 'radio_controller_test.dart' show channelMessageFrame, scriptedTransport;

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
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  String? launchThread;

  setUp(() {
    calls.clear();
    launchThread = null;
    ChatNotifications.hidePreviews = false;
    ChatNotifications.ensureHandler();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ChatNotifications.channel,
      (MethodCall call) async {
        calls.add(call);
        if (call.method == 'getLaunchThread') return launchThread;
        return null;
      },
    );
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ChatNotifications.channel,
      null,
    );
  });

  test('show and cancel use one method channel per conversation', () async {
    await ChatNotifications.show(
      threadKey: 'contact:abc',
      title: 'Anne',
      body: 'hello',
    );
    expect(calls.last.method, 'notify');
    expect(calls.last.arguments, <String, Object?>{
      'threadKey': 'contact:abc',
      'title': 'Anne',
      'body': 'hello',
      'hidePreviews': false,
    });

    await ChatNotifications.cancel('contact:abc');
    expect(calls.last.method, 'cancel');
    expect(calls.last.arguments, <String, String>{'threadKey': 'contact:abc'});
  });

  test('hide-previews travels with the notification', () async {
    ChatNotifications.hidePreviews = true;
    await ChatNotifications.show(
      threadKey: 'contact:abc',
      title: 'Anne',
      body: 'hello',
    );
    expect(
      (calls.last.arguments as Map<Object?, Object?>)['hidePreviews'],
      isTrue,
    );
  });

  test('a cold-start thread key is requested from the shell', () async {
    launchThread = 'channel:0';
    expect(await ChatNotifications.takeLaunchThread(), 'channel:0');
    expect(await ChatNotifications.takeLaunchThread(), 'channel:0');
    expect(calls.last.method, 'getLaunchThread');
  });

  test(
    'a native notification tap becomes a thread key on the stream',
    () async {
      final tap = ChatNotifications.taps.first;
      await binding.defaultBinaryMessenger.handlePlatformMessage(
        ChatNotifications.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('notificationTap', <String, String>{
            'threadKey': 'contact:abc',
          }),
        ),
        (_) {},
      );
      expect(await tap, 'contact:abc');
    },
  );

  test('a drained direct message notifies with the contact title', () async {
    final notified = <(String, String, String)>[];
    final controller = RadioController(
      AppModel(),
      onInboundNotification: (String key, String title, String body) {
        notified.add((key, title, body));
      },
    );
    final transport = scriptedTransport();
    await controller.attach(transport);
    await _drain(transport, contactMessageFrame(0, 'hello'));

    expect(notified, hasLength(1));
    expect(notified.single.$1, 'contact:010203040506');
    expect(notified.single.$2, 'drifty');
    expect(notified.single.$3, 'hello');
    await controller.disconnect();
  });

  test(
    'a channel notification uses the local alias of a known sender',
    () async {
      final model = AppModel();
      final notified = <(String, String, String)>[];
      final controller = RadioController(
        model,
        onInboundNotification: (String key, String title, String body) {
          notified.add((key, title, body));
        },
      );
      final transport = scriptedTransport();
      await controller.attach(transport);
      model.putContact(
        model
            .contactById('010203040506')!
            .copyWith(
              name: 'goreth',
              advertName: 'goreth',
              localName: 'headless',
            ),
      );
      await _drain(transport, channelMessageFrame('goreth: hi'));

      expect(notified, hasLength(1));
      expect(notified.single.$1, 'channel:0');
      expect(notified.single.$3, 'headless: hi');
      await controller.disconnect();
    },
  );

  test('CLI replies do not notify', () async {
    final notified = <(String, String, String)>[];
    final controller = RadioController(
      AppModel(),
      onInboundNotification: (String key, String title, String body) {
        notified.add((key, title, body));
      },
    );
    final transport = scriptedTransport();
    await controller.attach(transport);
    await _drain(transport, contactMessageFrame(1, 'Uptime: 10s'));

    expect(notified, isEmpty);
    await controller.disconnect();
  });

  test('the open thread does not notify', () async {
    final model = AppModel();
    final notified = <(String, String, String)>[];
    final controller = RadioController(
      model,
      onInboundNotification: (String key, String title, String body) {
        notified.add((key, title, body));
      },
    );
    final transport = scriptedTransport();
    await controller.attach(transport);
    model.activeThread = 'contact:010203040506';
    await _drain(transport, contactMessageFrame(0, 'seen live'));

    expect(notified, isEmpty);
    await controller.disconnect();
  });

  test('a muted conversation does not notify', () async {
    final model = AppModel();
    model.setMuted('contact:010203040506', true);
    final notified = <(String, String, String)>[];
    final controller = RadioController(
      model,
      onInboundNotification: (String key, String title, String body) {
        notified.add((key, title, body));
      },
    );
    final transport = scriptedTransport();
    await controller.attach(transport);
    await _drain(transport, contactMessageFrame(0, 'quiet'));

    expect(notified, isEmpty);
    await controller.disconnect();
  });
}

Future<void> _drain(FakeTransport transport, List<int> frame) async {
  final base = transport.onSend!;
  var drained = false;
  transport.onSend = (Uint8List outgoing) {
    if (outgoing[0] == Command.syncNextMessage) {
      if (!drained) {
        drained = true;
        transport.emit(frame);
      } else {
        transport.emit(<int>[0x0A]);
      }
    } else {
      base(outgoing);
    }
  };
  transport.emit(<int>[PushCode.messagesWaiting]);
  await Future<void>.delayed(const Duration(milliseconds: 20));
}
