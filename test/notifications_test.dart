import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshbase/core/app_model.dart';
import 'package:meshbase/core/channel_notifications.dart';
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

/// A channel frame whose text is encoded as UTF-8, for non-ASCII boundaries.
List<int> _utf8ChannelFrame(String text) => <int>[
  0x08,
  0,
  0,
  0,
  ...le32(1700000000),
  ...utf8.encode(text),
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

  test('open per-conversation settings with just the key', () async {
    await ChatNotifications.configureSound('channel:0');
    expect(calls.single.method, 'sound');
    expect(calls.single.arguments, {'threadKey': 'channel:0'});
  });

  test('quick reply validates identity, privacy and single-frame budget before queueing', () async {
    final model = AppModel();
    final controller = RadioController(model);
    await controller.attach(scriptedTransport());
    addTearDown(() => controller.disconnect());
    await controller.pauseOutbox(true);
    const thread = 'contact:010203040506';
    final identity = controller.replyIdentity(thread)!;
    expect(await controller.quickReply(thread, 'old radio', 'hi'), isFalse);
    expect(await controller.quickReply('channel:0', identity, 'hi'), isFalse);
    expect(
      await controller.quickReply(
        thread,
        identity,
        'x' * (maxDirectTextBytes + 1),
      ),
      isFalse,
    );
    ChatNotifications.hidePreviews = true;
    expect(await controller.quickReply(thread, identity, 'hi'), isFalse);
    ChatNotifications.hidePreviews = false;
    expect(await controller.quickReply(thread, identity, ' hi '), isTrue);
    expect(controller.waiting.single.$2.text, 'hi');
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

  test('mentions-only channel notifies on a bracketed body mention', () async {
    final model = AppModel();
    model.setNotificationMode(
      'channel:0',
      ChannelNotificationMode.mentionsOnly,
    );
    final notified = <(String, String, String)>[];
    final controller = RadioController(
      model,
      onInboundNotification: (String key, String title, String body) {
        notified.add((key, title, body));
      },
    );
    final transport = scriptedTransport();
    await controller.attach(transport);
    await _drain(transport, channelMessageFrame('goreth: hey @[drifty]'));

    expect(notified, hasLength(1));
    expect(notified.single.$1, 'channel:0');
    expect(notified.single.$2, 'Public');
    expect(notified.single.$3, 'goreth: hey @[drifty]');
    expect(model.unreadFor('channel:0'), 1);
    await controller.disconnect();
  });

  test(
    'mentions-only plain mentions use case-insensitive boundaries',
    () async {
      final model = AppModel();
      model.setNotificationMode(
        'channel:0',
        ChannelNotificationMode.mentionsOnly,
      );
      final notified = <(String, String, String)>[];
      final controller = RadioController(
        model,
        onInboundNotification: (String key, String title, String body) {
          notified.add((key, title, body));
        },
      );
      final transport = scriptedTransport();
      await controller.attach(transport);
      // Boundary-accepted plain mentions.
      await _drain(transport, channelMessageFrame('goreth: hi @drifty!'));
      await _drain(transport, channelMessageFrame('goreth: hi @DRIFTY'));
      // Adjacent letter, underscore, Unicode letter or claimed membership of a
      // longer name rejects the plain form.
      await _drain(transport, channelMessageFrame('goreth: hi @driftyx'));
      await _drain(transport, channelMessageFrame('goreth: hi _@drifty'));
      await _drain(transport, channelMessageFrame('goreth: hi @drifty_'));
      await _drain(transport, _utf8ChannelFrame('goreth: hi @driftyé'));

      expect(notified, hasLength(2));
      expect(notified[0].$3, 'goreth: hi @drifty!');
      expect(notified[1].$3, 'goreth: hi @DRIFTY');
      // Unread counting is the ordinary path and is not filtered by the mode.
      expect(model.unreadFor('channel:0'), 6);
      await controller.disconnect();
    },
  );

  test('mentions-only matches the body, not the claimed sender name', () async {
    final model = AppModel();
    model.setNotificationMode(
      'channel:0',
      ChannelNotificationMode.mentionsOnly,
    );
    final notified = <(String, String, String)>[];
    final controller = RadioController(
      model,
      onInboundNotification: (String key, String title, String body) {
        notified.add((key, title, body));
      },
    );
    final transport = scriptedTransport();
    await controller.attach(transport);
    // A sender claiming the local node name is not a mention.
    await _drain(transport, channelMessageFrame('drifty: hello everyone'));
    expect(notified, isEmpty);
    // The same body text with the mention is matched after _splitSender.
    await _drain(transport, channelMessageFrame('goreth: @drifty hello'));
    expect(notified, hasLength(1));
    expect(notified.single.$3, 'goreth: @drifty hello');
    await controller.disconnect();
  });

  test(
    'mentions-only never matches with a missing or empty local name',
    () async {
      final model = AppModel();
      model.setNotificationMode(
        'channel:0',
        ChannelNotificationMode.mentionsOnly,
      );
      final notified = <(String, String, String)>[];
      final controller = RadioController(
        model,
        onInboundNotification: (String key, String title, String body) {
          notified.add((key, title, body));
        },
      );
      final transport = scriptedTransport();
      await controller.attach(transport);
      expect(model.device?.nodeName, 'drifty');

      model.updateDevice(_deviceNamed('', model));
      await _drain(transport, channelMessageFrame('goreth: hey @[drifty]'));
      expect(notified, isEmpty);

      model.device = null;
      await _drain(transport, channelMessageFrame('goreth: hey @drifty'));
      expect(notified, isEmpty);
      await controller.disconnect();
    },
  );

  test(
    'mentions-only leaves unread counts alone and mute still silences',
    () async {
      final model = AppModel();
      model.setNotificationMode(
        'channel:0',
        ChannelNotificationMode.mentionsOnly,
      );
      final notified = <(String, String, String)>[];
      final controller = RadioController(
        model,
        onInboundNotification: (String key, String title, String body) {
          notified.add((key, title, body));
        },
      );
      final transport = scriptedTransport();
      await controller.attach(transport);

      await _drain(transport, channelMessageFrame('goreth: unrelated chatter'));
      expect(notified, isEmpty);
      expect(model.unreadFor('channel:0'), 1);

      await _drain(transport, channelMessageFrame('goreth: hey @[drifty]'));
      expect(notified, hasLength(1));
      expect(model.unreadFor('channel:0'), 2);

      model.setNotificationMode('channel:0', ChannelNotificationMode.muted);
      await _drain(transport, channelMessageFrame('goreth: hi @drifty'));
      expect(notified, hasLength(1));
      expect(model.unreadFor('channel:0'), 3);

      model.setNotificationMode('channel:0', ChannelNotificationMode.all);
      await _drain(transport, channelMessageFrame('goreth: unrelated again'));
      expect(notified, hasLength(2));
      expect(notified.last.$3, 'goreth: unrelated again');
      expect(model.unreadFor('channel:0'), 4);
      await controller.disconnect();
    },
  );
}

RadioDevice _deviceNamed(String nodeName, AppModel model) {
  final device = model.device!;
  return RadioDevice(
    name: device.name,
    firmware: device.firmware,
    nodeName: nodeName,
    publicKeyHex: device.publicKeyHex,
    channelSlots: device.channelSlots,
    contactCap: device.contactCap,
    freqKhz: device.freqKhz,
    bwHz: device.bwHz,
    sf: device.sf,
    cr: device.cr,
    txPowerDbm: device.txPowerDbm,
    batteryMv: device.batteryMv,
    storageUsedKb: device.storageUsedKb,
    storageTotalKb: device.storageTotalKb,
    pathHashMode: device.pathHashMode,
  );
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
